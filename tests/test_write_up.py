"""Every large number in the README and the finance summary must come from our results."""

import re

import pytest

from database import PROJECT, connect_in_memory
from run_cleaning import build_clean
from run_exceptions import build_exceptions
from run_payment_matching import build_payment_matching
from run_performance import build_performance
from run_reconciliation import build_reconciliation
from run_sales_checks import build_sales_checks

DOCUMENTS = [PROJECT / "README.md", PROJECT / "docs" / "finance_summary.md"]


@pytest.fixture(scope="module")
def con():
    con = connect_in_memory()
    for build in [build_clean, build_sales_checks, build_payment_matching,
                  build_reconciliation, build_exceptions, build_performance]:
        build(con)
    return con


@pytest.fixture(scope="module")
def our_numbers(con):
    rows = con.execute(
        """
        SELECT abs(kes) FROM bridges
        UNION ALL SELECT kes FROM key_figures
        UNION ALL SELECT kes_value FROM exception_summary
        UNION ALL SELECT total_overdue FROM customer_ageing
        UNION ALL SELECT sum(total_overdue) FROM customer_ageing
        UNION ALL SELECT receipts FROM step_3_backtest
        UNION ALL SELECT sum(receipts) FROM step_3_backtest
        """
    ).fetchall()
    return {f"{value:,.0f}" for (value,) in rows}


@pytest.mark.parametrize("document", DOCUMENTS, ids=lambda path: path.name)
def test_every_large_number_is_one_of_ours(document, our_numbers):
    numbers = set(re.findall(r"\d{1,3}(?:,\d{3})+", document.read_text(encoding="utf-8")))
    assert numbers, "no numbers found"
    assert numbers <= our_numbers, numbers - our_numbers


def test_overdue_customers_are_the_top_five(con):
    text = DOCUMENTS[1].read_text(encoding="utf-8")
    listed = re.findall(r"^\| ([A-Z]\w+ [A-Z]\w+) \| ([\d,]+) \|$", text, flags=re.MULTILINE)
    expected = [
        (name.removesuffix(" Ltd"), f"{overdue:,.0f}")
        for name, overdue in con.execute(
            "SELECT distributor_name, total_overdue FROM customer_ageing ORDER BY total_overdue DESC LIMIT 5"
        ).fetchall()
    ]
    assert listed == expected


def test_counts_and_percentages_in_the_text(con):
    counts = dict(con.execute("SELECT exception_type, exceptions FROM exception_summary").fetchall())
    summary = DOCUMENTS[1].read_text(encoding="utf-8")
    readme = DOCUMENTS[0].read_text(encoding="utf-8")
    on_time = con.execute("SELECT pct_paid_on_time FROM performance_summary WHERE view = 'Total'").fetchone()[0]

    assert f"{counts['Suspected repeat invoice']} invoices that look like repeats" in summary
    assert f"{counts['Suspected double payment']} payments that look like they were made twice" in summary
    assert f"{counts['Delivery with no invoice']} deliveries, estimated value" in summary
    customers = con.execute(
        "SELECT count(DISTINCT distributor_id) FROM exceptions WHERE exception_type = 'Reversed M-Pesa receipt'"
    ).fetchone()[0]
    assert f"{customers} customers with reversed M-Pesa payments" in summary
    assert f"All {counts['Reversed M-Pesa receipt']} of those invoices" in summary
    assert f"{counts['Old invoice, nothing received']} invoices more than 90 days late" in summary
    assert f"{counts['Old price used']} invoice lines still used the old price" in summary
    assert f"{counts['Invoiced at year-end, not yet delivered']} year-end invoices" in summary
    assert f"On all {counts['Short delivery not credited']} short deliveries with no credit note" in readme
    assert f"Only {on_time}% of the money received arrived on time" in readme


@pytest.mark.parametrize("document", DOCUMENTS, ids=lambda path: path.name)
def test_document_says_the_data_is_simulated(document):
    assert "simulated" in document.read_text(encoding="utf-8")[:400]


def test_every_readme_link_exists():
    links = re.findall(r"\]\((?!http)([^)]+)\)", DOCUMENTS[0].read_text(encoding="utf-8"))
    assert links
    assert all((PROJECT / link).exists() for link in links)
