"""Stage 6: build the bridges and work out what is owed at 31 December 2025.

Run src/run_payment_matching.py first, then:  python src/run_reconciliation.py
"""

import duckdb

from database import DATABASE_FILE, PROJECT, markdown_table, run_sql_file

OUTPUTS = PROJECT / "outputs"
REPORT = PROJECT / "docs" / "reconciliation.md"
BRIDGES = ["1. Sales", "2. Receipts", "3. Warehouse", "4. Amount owed"]


def build_reconciliation(con):
    run_sql_file(con, "09_reconciliation.sql")


def write_report(con):
    sections = [
        "# Reconciliation at 31 December 2025 (stage 6)",
        "The data is simulated. This file is written by `src/run_reconciliation.py`.",
        "Each total is calculated separately from the steps above it. `difference` must be zero.",
    ]
    for bridge in BRIDGES:
        sections += [
            f"## Bridge {bridge}",
            markdown_table(
                con, f"SELECT kind, step, kes, difference FROM bridges WHERE bridge = '{bridge}' ORDER BY step_no"
            ),
        ]
    sections += [
        "## What the unpaid amount is made of",
        markdown_table(con, "SELECT * FROM amount_owed_split"),
        "## Separate measures",
        "These mean different things. Never add them together.",
        markdown_table(con, "SELECT * FROM key_figures"),
        "## Ten customers who owe the most",
        markdown_table(con, "SELECT * FROM customer_balances ORDER BY owes_us DESC LIMIT 10"),
    ]
    REPORT.write_text("\n\n".join(sections) + "\n", encoding="utf-8")


def main():
    con = duckdb.connect(str(DATABASE_FILE))
    build_reconciliation(con)
    for table in ["bridges", "key_figures", "customer_balances"]:
        con.table(table).df().to_csv(OUTPUTS / f"{table}.csv", index=False)
    con.sql("SELECT * FROM invoice_balances ORDER BY invoice_no").df().to_csv(
        OUTPUTS / "invoice_balances.csv", index=False
    )
    write_report(con)
    print(REPORT.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
