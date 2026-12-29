"""Stage 2: profile the raw data and list the problems. Fixes nothing.

Run with:  python src/run_profiling.py
"""

from database import PROJECT, connect_in_memory, load_raw, run_sql_file

OUTPUTS = PROJECT / "outputs"
REPORT = PROJECT / "docs" / "data_profile.md"


def profile_columns(con):
    """For every raw column, count blanks, stray spaces and distinct values."""
    columns = con.execute(
        """
        SELECT table_name, column_name FROM information_schema.columns
        WHERE table_name LIKE 'raw_%' ORDER BY table_name, ordinal_position
        """
    ).fetchall()
    queries = [
        f"""
        SELECT '{table[4:]}' AS table_name, '{column}' AS column_name,
               count(*) FILTER (WHERE trim({column}) = '') AS blanks,
               count(*) FILTER (WHERE {column} <> trim({column})) AS stray_spaces,
               count(DISTINCT {column}) AS distinct_values,
               min({column}) AS lowest_text, max({column}) AS highest_text
        FROM {table}
        """
        for table, column in columns
    ]
    con.execute("CREATE TABLE profile_columns AS " + " UNION ALL ".join(queries))


def build_profile(con):
    load_raw(con)
    run_sql_file(con, "01_profile_tables.sql")
    run_sql_file(con, "02_profile_problems.sql")
    profile_columns(con)


def markdown_table(con, query):
    result = con.execute(query)
    headings = [column[0] for column in result.description]
    lines = ["| " + " | ".join(headings) + " |", "|" + "---|" * len(headings)]
    for row in result.fetchall():
        cells = ["" if value is None else f"{value:,}" if not isinstance(value, str) else value for value in row]
        lines.append("| " + " | ".join(cells) + " |")
    return "\n".join(lines)


def write_report(con):
    sections = [
        "# Data profile (stage 2)",
        "The data is simulated. This file is written by `src/run_profiling.py`. Nothing has been fixed yet.",
        "`kes_value` is the value of the affected records. It is not a loss, and the values must "
        "not be added together, because one record can appear in several checks.",
        "## Tables and keys",
        markdown_table(con, "SELECT * FROM profile_tables"),
        "## Problems found",
        markdown_table(con, "SELECT * FROM profile_problems WHERE rows_affected > 0"),
        "## Evidence",
        markdown_table(con, "SELECT check_no, evidence, result FROM profile_evidence"),
        "## Checks that found nothing",
        markdown_table(con, "SELECT check_no, table_name, problem FROM profile_problems WHERE rows_affected = 0"),
    ]
    REPORT.write_text("\n\n".join(sections) + "\n", encoding="utf-8")


def main():
    con = connect_in_memory()
    build_profile(con)
    for table in ["profile_tables", "profile_columns", "profile_problems"]:
        con.table(table).df().to_csv(OUTPUTS / f"{table}.csv", index=False)
    write_report(con)
    print(REPORT.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
