"""Stage 7: list the exceptions and age the unpaid invoices.

Run src/run_reconciliation.py first, then:  python src/run_exceptions.py
"""

import duckdb

from database import DATABASE_FILE, PROJECT, markdown_table, run_sql_file

OUTPUTS = PROJECT / "outputs"
REPORT = PROJECT / "docs" / "exceptions_and_debt.md"


def build_exceptions(con):
    run_sql_file(con, "10_exceptions_and_ageing.sql")


def write_report(con):
    sections = [
        "# Exceptions and overdue debt at 31 December 2025 (stage 7)",
        "The data is simulated. This file is written by `src/run_exceptions.py`.",
        "An exception is something to investigate. It is not proof of fraud or of a mistake by "
        "any person. Late payment and normal part payments are not exceptions.",
        "## Exceptions by type",
        "Categories mean different things. Do not add them together. "
        "The full list is in `outputs/exceptions.csv`.",
        markdown_table(con, "SELECT * FROM exception_summary"),
        "## Suggested actions",
        markdown_table(con, "SELECT exception_type, suggested_action FROM exception_actions"),
        "## Check against stage 6",
        markdown_table(con, "SELECT * FROM exception_control"),
        "## Overdue ageing",
        markdown_table(con, "SELECT * FROM ageing_summary"),
        "## Ten customers with the most overdue",
        markdown_table(
            con,
            "SELECT distributor_name, sales_rep, credit_days, not_due, days_1_30, days_31_60, "
            "days_61_90, over_90, total_overdue FROM customer_ageing "
            "ORDER BY total_overdue DESC LIMIT 10",
        ),
    ]
    REPORT.write_text("\n\n".join(sections) + "\n", encoding="utf-8")


def main():
    con = duckdb.connect(str(DATABASE_FILE))
    build_exceptions(con)
    con.sql("SELECT * FROM exceptions ORDER BY exception_id").df().to_csv(
        OUTPUTS / "exceptions.csv", index=False
    )
    con.sql("SELECT * FROM invoice_ageing ORDER BY days_overdue DESC, invoice_no").df().to_csv(
        OUTPUTS / "invoice_ageing.csv", index=False
    )
    con.sql("SELECT * FROM customer_ageing ORDER BY total_overdue DESC, distributor_id").df().to_csv(
        OUTPUTS / "customer_ageing.csv", index=False
    )
    write_report(con)
    print(REPORT.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
