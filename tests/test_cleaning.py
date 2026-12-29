"""Check that cleaning adds up and that each rule did what the log says."""

import csv
from decimal import Decimal

import pytest

from database import RAW_FOLDER, connect_in_memory
from run_cleaning import build_clean


def csv_total(name, column):
    with open(RAW_FOLDER / f"{name}.csv", newline="", encoding="utf-8") as file:
        return sum(Decimal(row[column]) for row in csv.DictReader(file))


@pytest.fixture(scope="module")
def con():
    con = connect_in_memory()
    build_clean(con)
    return con


def one_value(con, query):
    return con.execute(query).fetchone()[0]


def test_control_check_has_no_differences(con):
    rows = con.execute("SELECT row_difference, kes_difference FROM cleaning_control").fetchall()
    assert rows == [(0, 0), (0, 0)]


def test_raw_minus_removed_equals_clean_using_the_csv_files(con):
    removed_sales = one_value(con, "SELECT sum(line_total::DECIMAL(18,2)) FROM removed_sales_copies")
    removed_mpesa = one_value(con, "SELECT sum(amount::DECIMAL(18,2)) FROM removed_mpesa_copies")
    raw_receipts = csv_total("mpesa_payments", "amount") + csv_total("bank_payments", "credit_amount")

    assert csv_total("sales_invoices", "line_total") - removed_sales == one_value(
        con, "SELECT sum(line_total) FROM clean_sales"
    )
    assert raw_receipts - removed_mpesa == one_value(con, "SELECT sum(amount) FROM clean_payments")


@pytest.mark.parametrize(
    "table, key",
    [
        ("clean_sales", "(invoice_no, product_code)"),
        ("clean_invoices", "invoice_no"),
        ("clean_deliveries", "(delivery_note_no, product_code)"),
        ("clean_payments", "payment_id"),
    ],
)
def test_key_is_unique(con, table, key):
    assert one_value(con, f"SELECT count(*) - count(DISTINCT {key}) FROM {table}") == 0


def test_invoice_table_keeps_the_sales_total(con):
    assert one_value(con, "SELECT sum(invoice_total) FROM clean_invoices") == one_value(
        con, "SELECT sum(line_total) FROM clean_sales"
    )


def test_calculated_quantities_match_the_delivery(con):
    matches = one_value(
        con,
        """
        SELECT count(*) FROM clean_sales AS s
        JOIN clean_deliveries AS d USING (invoice_no, product_code)
        WHERE s.qty_source = 'calculated' AND s.qty_cases = d.qty_delivered
        """,
    )
    assert matches == one_value(con, "SELECT count(*) FROM clean_sales WHERE qty_source = 'calculated'")


def test_every_delivery_is_1_to_3_days_after_its_invoice(con):
    assert con.execute(
        """
        SELECT min(d.delivery_date - i.invoice_date), max(d.delivery_date - i.invoice_date)
        FROM clean_deliveries AS d JOIN clean_invoices AS i USING (invoice_no)
        """
    ).fetchone() == (1, 3)


def test_standard_names_are_different_for_every_distributor(con):
    # If two distributors shared a standard name, payments would be duplicated by the join.
    assert one_value(
        con, "SELECT count(*) - count(DISTINCT standard_name(distributor_name)) FROM clean_distributors"
    ) == 0


def test_every_payment_has_a_distributor(con):
    assert one_value(con, "SELECT count(*) FROM clean_payments WHERE distributor_id IS NULL") == 0


def test_payer_agrees_with_the_owner_of_an_exact_invoice_reference(con):
    # Independent evidence that the name matching picked the right distributor.
    assert one_value(
        con,
        """
        SELECT count(*) FROM clean_payments AS p
        JOIN clean_invoices AS i ON p.typed_reference = i.invoice_no
        WHERE p.distributor_id <> i.distributor_id
        """,
    ) == 0


def test_bank_split_loses_no_text(con):
    assert one_value(
        con,
        """
        SELECT count(*) FROM clean_payments AS p
        JOIN raw_bank_payments AS b ON b.bank_reference = p.payment_id
        WHERE NOT ends_with(b.narration, concat_ws(' ', p.payer_name, p.typed_reference))
        """,
    ) == 0


def test_flagged_records_are_still_in_the_data(con):
    log = dict(con.execute("SELECT rule_no, rows_affected FROM cleaning_log").fetchall())
    assert log[5] == one_value(con, "SELECT count(*) FROM clean_invoices WHERE is_suspected_repeat")
    assert log[8] == one_value(con, "SELECT count(*) FROM clean_payments WHERE is_reversed")
