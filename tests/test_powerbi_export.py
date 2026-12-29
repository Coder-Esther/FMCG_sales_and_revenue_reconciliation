"""Check the exported star schema and that the DAX file only uses columns that exist."""

import csv
import re

import pytest

from database import PROJECT, connect_in_memory
from run_cleaning import build_clean
from run_exceptions import build_exceptions
from run_payment_matching import build_payment_matching
from run_performance import build_performance
from run_powerbi_export import EXPORTS, build_star_schema, export_csv_files
from run_reconciliation import build_reconciliation
from run_sales_checks import build_sales_checks

DAX = (PROJECT / "docs" / "power_bi_measures.dax").read_text(encoding="utf-8")

RELATIONSHIPS = [
    ("dim_date", "date", "fact_sales", "invoice_date"),
    ("dim_date", "date", "fact_invoices", "invoice_date"),
    ("dim_date", "date", "fact_payments", "payment_date"),
    ("dim_date", "date", "fact_targets", "month_start"),
    ("dim_date", "date", "fact_exceptions", "exception_date"),
    ("dim_distributor", "distributor_id", "fact_sales", "distributor_id"),
    ("dim_distributor", "distributor_id", "fact_invoices", "distributor_id"),
    ("dim_distributor", "distributor_id", "fact_payments", "distributor_id"),
    ("dim_distributor", "distributor_id", "fact_targets", "distributor_id"),
    ("dim_distributor", "distributor_id", "fact_exceptions", "distributor_id"),
    ("dim_product", "product_code", "fact_sales", "product_code"),
    ("dim_exception_type", "exception_type", "fact_exceptions", "exception_type"),
    ("dim_age_band", "age_band_id", "fact_invoices", "age_band_id"),
]


@pytest.fixture(scope="module")
def con():
    con = connect_in_memory()
    for build in [build_clean, build_sales_checks, build_payment_matching, build_reconciliation,
                  build_exceptions, build_performance, build_star_schema]:
        build(con)
    return con


@pytest.fixture(scope="module")
def exported(con, tmp_path_factory):
    folder = tmp_path_factory.mktemp("powerbi")
    export_csv_files(con, folder)
    tables = {}
    for path in folder.glob("*.csv"):
        with open(path, newline="", encoding="utf-8") as file:
            tables[path.stem] = list(csv.DictReader(file))
    return tables


@pytest.mark.parametrize("dimension, key, fact, column", RELATIONSHIPS)
def test_relationship_is_one_to_many_and_complete(exported, dimension, key, fact, column):
    keys = [row[key] for row in exported[dimension]]
    assert len(keys) == len(set(keys)), "dimension key repeats"
    assert {row[column] for row in exported[fact]} <= set(keys), "fact value missing from dimension"


def test_every_table_is_exported_in_full(con, exported):
    assert len(exported) == len(EXPORTS)
    for table, (file_name, _) in EXPORTS.items():
        assert len(exported[file_name]) == con.execute(f"SELECT count(*) FROM {table}").fetchone()[0]


def test_check_values_agree_with_earlier_stages(con):
    values = dict(con.execute("SELECT measure, value FROM dashboard_check_values").fetchall())
    key_figures = dict(con.execute("SELECT figure, kes::DOUBLE FROM key_figures").fetchall())
    net_sales = con.execute("SELECT sum(correct_amount)::DOUBLE FROM invoice_balances").fetchone()[0]
    assert values["Net Sales"] == net_sales
    assert values["Unpaid Total"] == key_figures["Unpaid invoices"]
    assert values["Under-billing"] == key_figures["Under-billing"]
    assert values["Overstated Sales"] == key_figures["Overstated sales"]
    assert values["Overstated Receipts"] == key_figures["Overstated receipts"]
    assert values["May Owe Customers"] == key_figures["Money that may be owed to customers"]
    assert values["Bridge Check"] == 0


def test_bridge_step_labels_are_unique(exported):
    labels = [row["step_label"] for row in exported["bridge_steps"]]
    assert len(labels) == len(set(labels))


def test_dax_only_uses_columns_and_measures_that_exist(exported):
    measures = set(re.findall(r"MEASURE \w+\[([^\]]+)\]", DAX))
    code = re.sub(r"//.*", "", DAX)
    code = re.sub(r"MEASURE \w+\[[^\]]+\]", "", code)
    for table, column in re.findall(r"(\w+)\[([^\]]+)\]", code):
        assert column in exported[table][0], f"{table}[{column}]"
    for name in re.findall(r"(?<!\w)\[([^\]]+)\]", code):
        assert name in measures or name == "Value1", name


def test_dax_text_filters_match_real_values(exported):
    categories = {row["exception_category"] for row in exported["dim_exception_type"]}
    used = re.findall(r'exception_category\] = "([^"]+)"', DAX)
    assert len(used) == 4 and set(used) <= categories
    statuses = {row["status"] for row in exported["fact_payments"]}
    assert set(re.findall(r'fact_payments\[status\] (?:=|<>) "([^"]+)"', DAX)) <= statuses


def test_dax_brackets_balance():
    code = re.sub(r"//.*", "", DAX)
    for left, right in ["()", "[]", "{}"]:
        assert code.count(left) == code.count(right)


def test_dax_checks_the_same_measures_as_our_list(con):
    listed = re.findall(r'\( \d+, "([^"]+)", \[([^\]]+)\] \)', DAX)
    ours = [row[0] for row in con.execute("SELECT measure FROM dashboard_check_values ORDER BY no").fetchall()]
    assert [name for name, _ in listed] == ours
    assert all(name == measure for name, measure in listed)
