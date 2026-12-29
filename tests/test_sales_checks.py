"""Check the stage 4 joins, arithmetic and findings."""

import pytest

from database import connect_in_memory
from run_cleaning import build_clean
from run_sales_checks import build_sales_checks


@pytest.fixture(scope="module")
def con():
    con = connect_in_memory()
    build_clean(con)
    build_sales_checks(con)
    return con


def one_value(con, query):
    return con.execute(query).fetchone()[0]


def test_joins_keep_rows_and_kes(con):
    for name, rows_before, rows_after, kes_before, kes_after in con.execute(
        "SELECT * FROM sales_check_control"
    ).fetchall():
        assert (rows_before, kes_before) == (rows_after, kes_after), name


def test_every_line_found_a_list_price(con):
    assert one_value(con, "SELECT count(*) FROM checked_sales WHERE list_price IS NULL") == 0


def test_list_price_matches_a_python_lookup(con):
    prices = con.execute(
        "SELECT product_code, effective_from, list_price FROM clean_price_list ORDER BY effective_from"
    ).fetchall()
    for product, day, sql_price in con.execute(
        "SELECT product_code, invoice_date, list_price FROM checked_sales"
    ).fetchall():
        valid = [price for code, start, price in prices if code == product and start <= day]
        assert sql_price == valid[-1]


def test_effects_explain_every_line_exactly(con):
    # expected total + the three effects must equal what was billed, line by line.
    assert one_value(
        con,
        """
        SELECT count(*) FROM checked_sales
        WHERE expected_total + price_effect + discount_effect + calculation_effect <> line_total
        """,
    ) == 0


def test_short_cases_equal_billed_minus_delivered(con):
    billed = one_value(con, "SELECT sum(qty_cases) FROM checked_sales WHERE has_delivery")
    delivered = one_value(
        con, "SELECT sum(qty_delivered) FROM clean_deliveries WHERE invoice_no IS NOT NULL"
    )
    assert one_value(con, "SELECT sum(qty_short) FROM checked_sales") == billed - delivered
    assert one_value(con, "SELECT min(qty_short) FROM checked_sales") == 0


def test_every_short_line_is_either_credited_or_a_finding(con):
    short = one_value(con, "SELECT count(*) FROM checked_sales WHERE qty_short > 0")
    credited = one_value(
        con, "SELECT count(*) FROM checked_credit_notes WHERE reason = 'Short delivery'"
    )
    findings = one_value(
        con, "SELECT count(*) FROM sales_findings WHERE finding_type = 'Short delivery not credited'"
    )
    assert short == credited + findings


def test_every_delivery_without_an_invoice_is_a_finding(con):
    assert one_value(
        con, "SELECT count(*) FROM sales_findings WHERE finding_type = 'Delivery with no invoice'"
    ) == one_value(con, "SELECT count(*) FROM clean_deliveries WHERE invoice_no IS NULL")


def test_findings_are_unique_and_positive(con):
    assert one_value(con, "SELECT min(kes_value) FROM sales_findings") > 0
    assert one_value(
        con,
        """
        SELECT count(*) - count(DISTINCT (finding_type, reference, coalesce(product_code, '')))
        FROM sales_findings
        """,
    ) == 0
