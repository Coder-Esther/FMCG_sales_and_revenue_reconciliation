"""Stage 5: match receipts to invoices and list the uncertain ones.

Run src/run_sales_checks.py first, then:  python src/run_payment_matching.py
"""

import duckdb

from database import DATABASE_FILE, PROJECT, markdown_table, run_sql_file

OUTPUTS = PROJECT / "outputs"
REPORT = PROJECT / "docs" / "payment_matching.md"


def build_payment_matching(con):
    run_sql_file(con, "08_payment_matching.sql")


def write_report(con):
    sections = [
        "# Payment matching (stage 5)",
        "The data is simulated. This file is written by `src/run_payment_matching.py`.",
        "## Results",
        markdown_table(con, "SELECT * FROM payment_match_summary"),
        "## How reliable is step 3?",
        "Receipts with a known invoice were matched again with the reference hidden.",
        markdown_table(con, "SELECT * FROM step_3_backtest"),
        "## Receipts to review",
        "These are not matched. Any invoice shown is a suggestion for a person to check.",
        markdown_table(
            con,
            "SELECT payment_id, payment_date::VARCHAR AS payment_date, distributor_name, "
            "amount, possible_invoices, reason FROM payment_review_list",
        ),
        "## Invoices that received more than was due",
        "Money that may belong to the customer. To investigate, not proof of an error.",
        markdown_table(con, "SELECT * FROM overpaid_invoices"),
    ]
    REPORT.write_text("\n\n".join(sections) + "\n", encoding="utf-8")


def main():
    con = duckdb.connect(str(DATABASE_FILE))
    build_payment_matching(con)
    con.sql("SELECT * FROM payment_matches ORDER BY payment_id").df().to_csv(
        OUTPUTS / "payment_matches.csv", index=False
    )
    con.table("payment_review_list").df().to_csv(OUTPUTS / "payment_review_list.csv", index=False)
    write_report(con)
    print(REPORT.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
