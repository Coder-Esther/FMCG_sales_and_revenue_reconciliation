"""Stage 3: load the raw tables, build the clean tables and log every rule.

Run with:  python src/run_cleaning.py
"""

from database import PROJECT, connect_new_file, load_raw, markdown_table, run_sql_file

OUTPUTS = PROJECT / "outputs"
REPORT = PROJECT / "docs" / "cleaning_log.md"

CLEANING_FILES = [
    "03_clean_reference_tables.sql",
    "04_clean_sales_and_deliveries.sql",
    "05_clean_payments.sql",
    "06_cleaning_log.sql",
]


def build_clean(con):
    load_raw(con)
    for file_name in CLEANING_FILES:
        run_sql_file(con, file_name)


def write_report(con):
    sections = [
        "# Cleaning log (stage 3)",
        "The data is simulated. This file is written by `src/run_cleaning.py`.",
        "`kes_effect` is how much a rule changed the total. `kes_flagged` is the value marked "
        "for review, which is still included in the total.",
        "## Rules",
        markdown_table(con, "SELECT * FROM cleaning_log"),
        "## Control check",
        "Both difference columns must be zero.",
        markdown_table(con, "SELECT * FROM cleaning_control"),
    ]
    REPORT.write_text("\n\n".join(sections) + "\n", encoding="utf-8")


def main():
    con = connect_new_file()
    build_clean(con)
    for table in ["cleaning_log", "cleaning_control"]:
        con.table(table).df().to_csv(OUTPUTS / f"{table}.csv", index=False)
    write_report(con)
    print(REPORT.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
