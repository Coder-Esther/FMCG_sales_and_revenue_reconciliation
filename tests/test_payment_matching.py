"""Check that receipts are matched once, matched sensibly and never lost."""

import pytest

from database import connect_in_memory
from run_cleaning import build_clean
from run_payment_matching import build_payment_matching
from run_sales_checks import build_sales_checks


@pytest.fixture(scope="module")
def con():
    con = connect_in_memory()
    build_clean(con)
    build_sales_checks(con)
    build_payment_matching(con)
    return con


def one_value(con, query):
    return con.execute(query).fetchone()[0]


@pytest.mark.parametrize(
    "typed, expected",
    [
        ("INV 00077", "INV-2025-00077"),
        ("INV-2025-O0460", "INV-2025-00460"),
        ("INV202500264", "INV-2025-00264"),
        ("inv-2025-00235", "INV-2025-00235"),
        ("457", "INV-2025-00457"),
        ("12", None),
        ("INV-2024-00077", None),
        ("deposit", None),
    ],
)
def test_clean_reference(con, typed, expected):
    assert con.execute("SELECT clean_reference(?)", [typed]).fetchone()[0] == expected


def test_every_receipt_appears_once_and_kes_is_unchanged(con):
    before = con.execute("SELECT count(*), sum(amount) FROM clean_payments").fetchone()
    after = con.execute("SELECT count(DISTINCT payment_id), sum(amount) FROM payment_matches").fetchone()
    assert before == after
    assert one_value(con, "SELECT count(*) FROM payment_matches") == before[0]


def test_amount_due_adds_up(con):
    assert one_value(con, "SELECT sum(amount_due) FROM invoice_due") == one_value(
        con,
        """
        SELECT (SELECT sum(line_total) FROM clean_sales)
             - (SELECT sum(amount) FROM clean_credit_notes)
             - (SELECT sum(kes_value) FROM sales_findings
                WHERE finding_type = 'Short delivery not credited')
        """,
    )


def test_matches_agree_on_customer_and_date(con):
    assert one_value(
        con,
        """
        SELECT count(*) FROM payment_matches AS m JOIN invoice_due AS i USING (invoice_no)
        WHERE m.distributor_id <> i.distributor_id OR m.payment_date < i.invoice_date
        """,
    ) == 0


def test_reversed_and_review_receipts_have_no_invoice(con):
    assert one_value(
        con, "SELECT count(*) FROM payment_matches WHERE status <> 'Matched' AND invoice_no IS NOT NULL"
    ) == 0


def test_every_uncertain_receipt_is_on_the_review_list(con):
    assert one_value(con, "SELECT count(*) FROM payment_review_list") == one_value(
        con, "SELECT count(*) FROM payment_matches WHERE status = 'Review'"
    )


def test_steps_2_and_3_never_cause_an_overpayment(con):
    assert one_value(
        con,
        """
        SELECT count(*) FROM payment_matches AS m JOIN overpaid_invoices AS o USING (invoice_no)
        WHERE m.method <> '1. Exact reference'
        """,
    ) == 0


def test_backtest_finds_no_wrong_invoice(con):
    outcomes = dict(con.execute("SELECT outcome, receipts FROM step_3_backtest").fetchall())
    assert "Matched to the WRONG invoice" not in outcomes
    assert sum(outcomes.values()) == one_value(
        con, "SELECT count(*) FROM payment_matches WHERE method = '1. Exact reference'"
    )
