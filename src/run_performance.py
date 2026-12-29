"""Stage 8: sales against target, gross margin, returns and payment speed.

Run src/run_exceptions.py first, then:  python src/run_performance.py
"""

import duckdb

from database import DATABASE_FILE, PROJECT, markdown_table, run_sql_file

OUTPUTS = PROJECT / "outputs"
REPORT = PROJECT / "docs" / "performance.md"


def build_performance(con):
    run_sql_file(con, "11_performance.sql")


def summary_table(con, view, order_by="net_sales DESC"):
    return markdown_table(
        con,
        f"SELECT * EXCLUDE (view) FROM performance_summary WHERE view = '{view}' ORDER BY {order_by}",
    )


def write_report(con):
    sections = [
        "# Performance in 2025 (stage 8)",
        "The data is simulated. This file is written by `src/run_performance.py`.",
        "Sales are the correct net sales from stage 6. Payment speed covers only money already "
        "received, so customers who have not paid at all look faster than they are. "
        "Read it together with the overdue column.",
        "Margin uses one cost per product for the whole year, because the data has no cost history. "
        "If supplier costs rose with our prices in July, the margin from July onwards is overstated.",
        "## Total",
        summary_table(con, "Total"),
        "## By month",
        markdown_table(
            con,
            "SELECT strftime(month_start, '%Y-%m') AS month, * EXCLUDE (month_start) "
            "FROM performance_by_month ORDER BY month",
        ),
        "## By region",
        summary_table(con, "Region"),
        "## By sales rep",
        summary_table(con, "Sales rep"),
        "## By product",
        markdown_table(con, "SELECT * FROM performance_by_product ORDER BY net_sales DESC"),
        "## By distributor",
        summary_table(con, "Distributor"),
    ]
    REPORT.write_text("\n\n".join(sections) + "\n", encoding="utf-8")


def main():
    con = duckdb.connect(str(DATABASE_FILE))
    build_performance(con)
    for table, order_by in [
        ("performance_summary", "view, name"),
        ("performance_by_product", "product_code"),
        ("performance_by_month", "month_start"),
    ]:
        con.sql(f"SELECT * FROM {table} ORDER BY {order_by}").df().to_csv(
            OUTPUTS / f"{table}.csv", index=False
        )
    write_report(con)
    print(REPORT.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
