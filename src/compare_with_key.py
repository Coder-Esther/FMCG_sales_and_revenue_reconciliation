"""Stage 9: compare our results with the answer key.

The key stays outside the project's files and is never committed.
Run with:  python src/compare_with_key.py <folder with the key> <before|after>
"""

import sys
from pathlib import Path

import duckdb

from database import DATABASE_FILE, PROJECT, markdown_table, run_sql_file

OUTPUTS = PROJECT / "outputs"
REPORT = PROJECT / "docs" / "key_check.md"


def compare(con, key_folder):
    con.execute(
        """
        CREATE TEMP TABLE key_errors AS
        SELECT error_type, reference, kes_impact::DECIMAL(18,2) AS kes
        FROM read_csv(?, header = true, all_varchar = true)
        """,
        [str(Path(key_folder) / "planted_errors.csv")],
    )
    run_sql_file(con, "12_key_check.sql")


def write_report(con, key_folder):
    before = str(OUTPUTS / "key_check_before.csv")
    after = str(OUTPUTS / "key_check_after.csv")
    totals = str(Path(key_folder) / "control_totals.csv")
    con.execute("CREATE TEMP TABLE key_totals AS SELECT * FROM read_csv(?, header = true)", [totals])
    sections = [
        "# Answer key check (stage 9)",
        "The data is simulated, so the errors were planted and could be checked against a key. "
        "This file is written by `src/compare_with_key.py`. The key itself is not in this repository.",
        "## Records found, before and after one fix",
        markdown_table(
            con,
            f"""
            SELECT error_type, b.in_key, b.found AS found_before, a.found AS found_after,
                   b.flagged_wrongly AS wrong_before, a.flagged_wrongly AS wrong_after,
                   round(a.kes_difference, 2) AS kes_difference_after
            FROM read_csv('{before}') AS b JOIN read_csv('{after}') AS a USING (error_type)
            ORDER BY error_type
            """,
        ),
        "**The fix:** invoices more than 90 days overdue with no payment were in the ageing report but "
        "not in the exceptions table. They now have their own exception type. No total changed.",
        "**Not fixed:** one payment with no reference is still on the review list. It equals 60% of an "
        "invoice, which suggests a part payment, but the data alone cannot prove it.",
        "**Exceptions the key does not list:** these are not planted errors. The first follows from line "
        "totals that were too high, and the other two need a person to confirm them.",
        markdown_table(
            con,
            "SELECT exception_type, count(*) AS exceptions, sum(kes_value) AS kes FROM exceptions "
            "WHERE exception_type IN ('Customer paid an overcharge', 'Payment not matched', "
            "'Invoiced at year-end, not yet delivered') GROUP BY exception_type ORDER BY exception_type",
        ),
        "## Control totals",
        markdown_table(
            con,
            """
            WITH ours (step, total, key_name, our_kes) AS (
                SELECT 1, 'Net sales', 'Net sales', sum(correct_amount) FROM invoice_balances
                UNION ALL
                SELECT 2, 'Valid receipts', 'Valid receipts', sum(amount) FROM clean_payments WHERE NOT is_reversed
                UNION ALL
                SELECT 3, 'Net sales less valid receipts', 'Net receivable',
                       (SELECT sum(correct_amount) FROM invoice_balances)
                         - (SELECT sum(amount) FROM clean_payments WHERE NOT is_reversed)
            )
            SELECT o.total, k.kes::DECIMAL(18,2) AS key_kes, o.our_kes,
                   o.our_kes - k.kes::DECIMAL(18,2) AS difference
            FROM ours AS o JOIN key_totals AS k ON starts_with(k.control_total, o.key_name)
            ORDER BY o.step
            """,
        ),
        "The difference is a choice, not an error. We also deduct short deliveries with no credit note "
        "and line totals that were too high. The key deducts only credit notes that were issued.",
        markdown_table(
            con,
            "SELECT exception_type, -sum(kes_value) AS effect_on_our_net_sales FROM exceptions "
            "WHERE exception_type IN ('Short delivery not credited', 'Line total too high') "
            "GROUP BY exception_type ORDER BY exception_type",
        ),
        "## Limits",
        "A high score here does not promise the same result on real data. Planted errors follow neat "
        "patterns, and real records are messier.",
    ]
    REPORT.write_text("\n\n".join(sections) + "\n", encoding="utf-8")


def main():
    key_folder, label = sys.argv[1], sys.argv[2]
    con = duckdb.connect(str(DATABASE_FILE), read_only=True)
    compare(con, key_folder)
    con.table("key_summary").df().to_csv(OUTPUTS / f"key_check_{label}.csv", index=False)
    if label == "after":
        write_report(con, key_folder)
    print(markdown_table(con, "SELECT * FROM key_summary"))
    print("\nNot an exact match:")
    print(markdown_table(con, "SELECT * FROM key_comparison WHERE key_reference IS NULL "
                              "OR our_reference IS NULL OR abs(key_kes - our_kes) > 0.02 "
                              "ORDER BY error_type, key_reference"))


if __name__ == "__main__":
    main()
