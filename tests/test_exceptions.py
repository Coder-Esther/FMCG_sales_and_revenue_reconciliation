"""Check the exceptions table and the overdue ageing."""

from datetime import date

import pytest

from database import connect_in_memory
from run_cleaning import build_clean
from run_exceptions import build_exceptions
from run_payment_matching import build_payment_matching
from run_reconciliation import build_reconciliation
from run_sales_checks import build_sales_checks


@pytest.fixture(scope="module")
def con():
    con = connect_in_memory()
    build_clean(con)
    build_sales_checks(con)
    build_payment_matching(con)
    build_reconciliation(con)
    build_exceptions(con)
    return con


def one_value(con, query):
    return con.execute(query).fetchone()[0]


def test_exceptions_agree_with_stage_6(con):
    rows = con.execute("SELECT figure, difference FROM exception_control").fetchall()
    assert len(rows) == 5
    assert all(difference == 0 for _, difference in rows)


def test_every_exception_is_complete(con):
    assert one_value(
        con,
        """
        SELECT count(*) FROM exceptions
        WHERE reference IS NULL OR evidence IS NULL OR suggested_action IS NULL
           OR distributor_id IS NULL OR kes_value IS NULL OR kes_value <= 0
        """,
    ) == 0


def test_exception_ids_are_unique(con):
    assert one_value(con, "SELECT count(*) - count(DISTINCT exception_id) FROM exceptions") == 0


def test_normal_part_payments_are_not_exceptions(con):
    assert one_value(
        con,
        """
        SELECT count(*) FROM exceptions AS e JOIN invoice_balances AS b ON b.invoice_no = e.reference
        WHERE e.exception_type = 'Unexplained short payment'
          AND (abs(b.received - b.correct_amount * 0.6) <= 1 OR abs(b.received - b.correct_amount * 0.4) <= 1)
        """,
    ) == 0


def test_ageing_adds_back_to_the_amount_owed(con):
    owed = one_value(con, "SELECT sum(unpaid) FROM invoice_balances")
    assert one_value(con, "SELECT sum(kes) FROM ageing_summary") == owed
    assert one_value(con, "SELECT sum(total_unpaid) FROM customer_ageing") == owed
    assert one_value(
        con, "SELECT sum(not_due + days_1_30 + days_31_60 + days_61_90 + over_90) FROM customer_ageing"
    ) == owed


def python_band(due_date):
    days = (date(2025, 12, 31) - due_date).days
    if days <= 0:
        return "1. Not due"
    if days <= 30:
        return "2. 1-30 days"
    if days <= 60:
        return "3. 31-60 days"
    if days <= 90:
        return "4. 61-90 days"
    return "5. Over 90 days"


def test_age_bands_match_a_python_calculation(con):
    for invoice, due_date, band in con.execute(
        "SELECT invoice_no, due_date, age_band FROM invoice_ageing"
    ).fetchall():
        assert band == python_band(due_date), invoice


def test_invoice_due_on_the_reporting_date_is_not_overdue(con):
    bands = con.execute(
        "SELECT DISTINCT age_band FROM invoice_ageing WHERE due_date = DATE '2025-12-31'"
    ).fetchall()
    assert bands == [("1. Not due",)]


def test_old_unpaid_invoices_are_listed_once(con):
    # Every invoice over 90 days overdue with no payment is either here or a reversed payment.
    listed = one_value(
        con, "SELECT count(*) FROM exceptions WHERE exception_type = 'Old invoice, nothing received'"
    )
    reversed_payments = one_value(
        con,
        """
        SELECT count(*) FROM invoice_ageing WHERE days_overdue > 90 AND received = 0
          AND invoice_no IN (SELECT clean_reference(typed_reference) FROM clean_payments WHERE is_reversed)
        """,
    )
    assert listed + reversed_payments == one_value(
        con, "SELECT count(*) FROM invoice_ageing WHERE days_overdue > 90 AND received = 0"
    )
