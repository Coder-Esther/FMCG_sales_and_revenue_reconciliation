"""Check that the reconciliation adds up, using a second method where possible."""

import csv
from collections import defaultdict
from decimal import Decimal

import pytest

from database import RAW_FOLDER, connect_in_memory
from run_cleaning import build_clean
from run_payment_matching import build_payment_matching
from run_reconciliation import build_reconciliation
from run_sales_checks import build_sales_checks


def build_all():
    con = connect_in_memory()
    build_clean(con)
    build_sales_checks(con)
    build_payment_matching(con)
    build_reconciliation(con)
    return con


@pytest.fixture(scope="module")
def con():
    return build_all()


def one_value(con, query):
    return con.execute(query).fetchone()[0]


def step_kes(con, bridge, step_no):
    return con.execute(
        "SELECT kes FROM bridges WHERE starts_with(bridge, ?) AND step_no = ?", [bridge, step_no]
    ).fetchone()[0]


def csv_total(name, column):
    with open(RAW_FOLDER / f"{name}.csv", newline="", encoding="utf-8") as file:
        return sum(Decimal(row[column]) for row in csv.DictReader(file))


def test_every_bridge_total_agrees(con):
    differences = con.execute("SELECT bridge, step, difference FROM bridges WHERE kind = 'total'").fetchall()
    assert len(differences) == 5
    for bridge, step, difference in differences:
        assert difference == 0, f"{bridge}: {step}"


def test_no_bridge_step_is_empty(con):
    assert one_value(con, "SELECT count(*) FROM bridges WHERE kes IS NULL OR kes = 0") == 0


def test_bridges_start_from_the_csv_files(con):
    assert step_kes(con, "1", 1) == csv_total("sales_invoices", "line_total")
    assert step_kes(con, "2", 1) == csv_total("mpesa_payments", "amount") + csv_total(
        "bank_payments", "credit_amount"
    )


def test_amount_owed_matches_a_python_calculation(con):
    owed = defaultdict(Decimal)
    repeats = {row[0] for row in con.execute(
        "SELECT invoice_no FROM clean_invoices WHERE is_suspected_repeat").fetchall()}
    lines = con.execute("SELECT * FROM checked_sales").df().to_dict("records")
    credited = set(con.execute(
        "SELECT invoice_no, product_code FROM clean_credit_notes WHERE reason = 'Short delivery'").fetchall())

    for line in lines:
        invoice = line["invoice_no"]
        if invoice in repeats:
            continue
        owed[invoice] += min(Decimal(str(line["line_total"])), Decimal(str(line["correct_calculation"])))
        if (invoice, line["product_code"]) not in credited:
            owed[invoice] -= Decimal(str(line["short_value"]))
    for invoice, amount in con.execute("SELECT invoice_no, amount FROM clean_credit_notes").fetchall():
        owed[invoice] -= amount
    for invoice, amount in con.execute(
        "SELECT invoice_no, amount FROM payment_matches WHERE status = 'Matched'").fetchall():
        owed[invoice] -= amount

    unpaid = sum(value for value in owed.values() if value > 0)
    overpaid = -sum(value for value in owed.values() if value < 0)
    assert unpaid == one_value(con, "SELECT sum(unpaid) FROM invoice_balances")
    assert overpaid == one_value(con, "SELECT sum(overpaid) FROM invoice_balances")


def test_one_balance_row_per_invoice(con):
    assert one_value(con, "SELECT count(*) FROM invoice_balances") == one_value(
        con, "SELECT count(*) FROM clean_invoices"
    )


def test_no_invoice_is_both_unpaid_and_overpaid(con):
    assert one_value(con, "SELECT count(*) FROM invoice_balances WHERE unpaid > 0 AND overpaid > 0") == 0


def test_splits_add_back_to_the_amount_owed(con):
    owed = one_value(con, "SELECT sum(unpaid) FROM invoice_balances")
    assert one_value(con, "SELECT sum(kes) FROM amount_owed_split") == owed
    assert one_value(con, "SELECT sum(owes_us) FROM customer_balances") == owed


def test_a_lost_payment_breaks_the_bridges():
    # Proves the difference column can fail: lose one matched payment and rebuild.
    broken = build_all()
    broken.execute(
        "DELETE FROM payment_matches WHERE payment_id = "
        "(SELECT min(payment_id) FROM payment_matches WHERE status = 'Matched')"
    )
    build_reconciliation(broken)
    assert one_value(broken, "SELECT count(*) FROM bridges WHERE difference <> 0") > 0
