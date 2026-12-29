"""Stage 4: check invoices against prices, discounts, arithmetic and deliveries.

Run src/run_cleaning.py first, then:  python src/run_sales_checks.py
"""

import duckdb

from database import DATABASE_FILE, PROJECT, markdown_table, run_sql_file

OUTPUTS = PROJECT / "outputs"
REPORT = PROJECT / "docs" / "sales_checks.md"


def build_sales_checks(con):
    run_sql_file(con, "07_sales_checks.sql")


def write_report(con):
    sections = [
        "# Sales checks (stage 4)",
        "The data is simulated. This file is written by `src/run_sales_checks.py`.",
        "A finding is something to investigate, not proof of wrongdoing. Categories mean different "
        "things, so they must not be added into one figure.",
        "## Findings",
        markdown_table(con, "SELECT * FROM sales_check_summary"),
        "## Discounts above the approved rate, by sales rep",
        markdown_table(con, "SELECT * FROM discount_by_rep"),
        "## Credit notes",
        markdown_table(con, "SELECT * FROM credit_note_summary"),
        "## Join control",
        "Rows and KES must be the same before and after.",
        markdown_table(con, "SELECT * FROM sales_check_control"),
    ]
    REPORT.write_text("\n\n".join(sections) + "\n", encoding="utf-8")


def main():
    con = duckdb.connect(str(DATABASE_FILE))
    build_sales_checks(con)
    con.sql(
        "SELECT * FROM sales_findings ORDER BY category, finding_type, reference, product_code"
    ).df().to_csv(OUTPUTS / "sales_findings.csv", index=False)
    write_report(con)
    print(REPORT.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
