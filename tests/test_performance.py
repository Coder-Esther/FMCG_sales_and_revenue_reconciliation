"""Check that the performance figures agree with the earlier stages."""

import pytest

from database import connect_in_memory
from run_cleaning import build_clean
from run_exceptions import build_exceptions
from run_payment_matching import build_payment_matching
from run_performance import build_performance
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
    build_performance(con)
    return con


def one_value(con, query):
    return con.execute(query).fetchone()[0]


def test_net_sales_agree_with_stage_6_in_every_view(con):
    expected = one_value(con, "SELECT sum(correct_amount) FROM invoice_balances")
    views = con.execute("SELECT view, sum(net_sales) FROM performance_summary GROUP BY view").fetchall()
    assert len(views) == 4
    assert all(total == expected for _, total in views)
    assert one_value(con, "SELECT sum(net_sales) FROM performance_by_product") == expected
    assert one_value(con, "SELECT sum(net_sales) FROM performance_by_month") == expected


def test_targets_are_not_multiplied_by_the_joins(con):
    expected = one_value(con, "SELECT sum(sales_target) FROM clean_targets")
    for _, total in con.execute(
        "SELECT view, sum(sales_target) FROM performance_summary GROUP BY view"
    ).fetchall():
        assert total == expected
    assert one_value(con, "SELECT sum(sales_target) FROM performance_by_month") == expected


def test_all_40_distributors_are_included(con):
    assert one_value(con, "SELECT count(*) FROM performance_by_distributor") == 40


def test_returns_agree_with_credit_notes(con):
    assert one_value(con, "SELECT sum(returns_value) FROM performance_lines") == one_value(
        con, "SELECT sum(amount) FROM clean_credit_notes WHERE reason <> 'Short delivery'"
    )


def test_cost_matches_a_python_calculation(con):
    costs = dict(con.execute("SELECT product_code, unit_cost FROM clean_products").fetchall())
    delivered_or_pending = con.execute(
        "SELECT product_code, sum(qty_cases - qty_short) FROM checked_sales "
        "WHERE NOT is_suspected_repeat GROUP BY product_code"
    ).fetchall()
    returned = dict(con.execute(
        "SELECT product_code, sum(qty_cases) FROM clean_credit_notes "
        "WHERE reason = 'Customer return' GROUP BY product_code"
    ).fetchall())
    expected = sum((cases - returned.get(code, 0)) * costs[code] for code, cases in delivered_or_pending)
    assert one_value(con, "SELECT sum(cost) FROM performance_lines") == expected


def test_payment_speed_leaves_out_only_suspected_double_payments(con):
    matched = one_value(con, "SELECT sum(amount) FROM payment_matches WHERE status = 'Matched'")
    doubles = one_value(
        con, "SELECT sum(kes_value) FROM exceptions WHERE exception_type = 'Suspected double payment'"
    )
    assert one_value(con, "SELECT sum(amount) FROM payment_speed") == matched - doubles
