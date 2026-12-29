"""Check the SQL profile against counts made a different way, in plain Python."""

import csv
from collections import Counter
from decimal import Decimal

import pytest

from database import RAW_FOLDER, connect_in_memory
from run_profiling import build_profile


def read_csv_rows(name):
    with open(RAW_FOLDER / f"{name}.csv", newline="", encoding="utf-8") as file:
        return list(csv.DictReader(file))


def extra_copies(rows):
    """Return one row for every copy beyond the first."""
    counts = Counter(tuple(row.items()) for row in rows)
    return [dict(row) for row, times in counts.items() for _ in range(times - 1)]


@pytest.fixture(scope="module")
def con():
    con = connect_in_memory()
    build_profile(con)
    return con


def get_check(con, check_no):
    return con.execute(
        "SELECT rows_affected, kes_value FROM profile_problems WHERE check_no = ?", [check_no]
    ).fetchone()


def test_every_csv_row_was_loaded(con):
    for table, row_count in con.execute("SELECT table_name, row_count FROM profile_tables").fetchall():
        assert row_count == len(read_csv_rows(table)), table


@pytest.mark.parametrize(
    "table, column",
    [("sales_invoices", "line_total"), ("mpesa_payments", "amount"), ("bank_payments", "credit_amount")],
)
def test_raw_kes_totals_survive_loading(con, table, column):
    sql_total = con.execute(f"SELECT sum({column}::DECIMAL(18,2)) FROM raw_{table}").fetchone()[0]
    assert sql_total == sum(Decimal(row[column]) for row in read_csv_rows(table))


@pytest.mark.parametrize(
    "check_no, table, column", [(1, "sales_invoices", "line_total"), (8, "mpesa_payments", "amount")]
)
def test_exact_copies(con, check_no, table, column):
    copies = extra_copies(read_csv_rows(table))
    assert get_check(con, check_no) == (len(copies), sum(Decimal(row[column]) for row in copies))


def test_removing_copies_leaves_the_rest_of_sales(con):
    raw, kept, copies = con.execute(
        """
        SELECT sum(line_kes),
               sum(line_kes) FILTER (WHERE copy_no = 1),
               sum(line_kes) FILTER (WHERE copy_no > 1)
        FROM p_lines_numbered
        """
    ).fetchone()
    assert raw == kept + copies


def test_repeat_invoice_join_does_not_multiply_rows(con):
    rows, invoices = con.execute(
        "SELECT count(*), count(DISTINCT invoice_no) FROM p_repeat_invoices"
    ).fetchone()
    assert rows == invoices


def test_every_receipt_has_one_reference_group(con):
    groups = dict(
        con.execute("SELECT reference_quality, count(*) FROM p_bank GROUP BY 1").fetchall()
    )
    assert groups["missing"] == get_check(con, 13)[0]
    assert groups["mistyped"] == get_check(con, 14)[0]
    assert sum(groups.values()) == len(read_csv_rows("bank_payments"))
