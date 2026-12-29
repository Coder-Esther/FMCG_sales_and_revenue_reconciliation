"""Stage 10: export the star schema for Power BI.

Run src/run_performance.py first, then:  python src/run_powerbi_export.py
"""

import duckdb

from database import DATABASE_FILE, PROJECT, run_sql_file

EXPORT_FOLDER = PROJECT / "outputs" / "powerbi"
CHECK_FILE = PROJECT / "docs" / "power_bi_check_values.md"

# Table in our database -> file name Power BI will use as the table name, and sort order
EXPORTS = {
    "dim_date": ("dim_date", "date"),
    "dim_distributor": ("dim_distributor", "distributor_id"),
    "dim_product": ("dim_product", "product_code"),
    "dim_exception_type": ("dim_exception_type", "exception_type"),
    "dim_age_band": ("dim_age_band", "age_band_id"),
    "fact_sales": ("fact_sales", "invoice_no, product_code"),
    "fact_invoices": ("fact_invoices", "invoice_no"),
    "fact_payments": ("fact_payments", "payment_id"),
    "fact_targets": ("fact_targets", "month_start, distributor_id"),
    "fact_exceptions": ("fact_exceptions", "exception_id"),
    "bridge_steps_pbi": ("bridge_steps", "step_label"),
}


def build_star_schema(con):
    run_sql_file(con, "13_star_schema.sql")


def export_csv_files(con, folder):
    folder.mkdir(parents=True, exist_ok=True)
    for table, (file_name, order_by) in EXPORTS.items():
        path = (folder / f"{file_name}.csv").as_posix()
        con.execute(f"COPY (SELECT * FROM {table} ORDER BY {order_by}) TO '{path}' (HEADER)")


def write_check_values(con):
    lines = [
        "# Power BI check values",
        "",
        "The data is simulated. This file is written by `src/run_powerbi_export.py`.",
        "With no filters or slicers applied, your measures should show these values.",
        "",
        "| Measure | Expected value |",
        "|---|---|",
    ]
    for measure, value in con.execute(
        "SELECT measure, value FROM dashboard_check_values ORDER BY no"
    ).fetchall():
        if measure.endswith("%"):
            text = f"{value:.2%}"
        elif measure.startswith("Avg Days"):
            text = f"{value:.1f}"
        elif measure in ("Customers Overdue", "Exception Count"):
            text = f"{value:,.0f}"
        else:
            text = f"{value:,.2f}"
        lines.append(f"| {measure} | {text} |")
    CHECK_FILE.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main():
    con = duckdb.connect(str(DATABASE_FILE))
    build_star_schema(con)
    export_csv_files(con, EXPORT_FOLDER)
    write_check_values(con)
    print(CHECK_FILE.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
