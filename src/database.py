"""Shared helpers for loading the raw files and running SQL files."""

from pathlib import Path

import duckdb

PROJECT = Path(__file__).resolve().parent.parent
RAW_FOLDER = PROJECT / "data" / "raw"
SQL_FOLDER = PROJECT / "sql"
DATABASE_FILE = PROJECT / "fmcg.duckdb"


def load_raw(con):
    """Load each CSV into a table called raw_<file name>.

    Every column is loaded as text, so DuckDB cannot guess a date format or
    hide a bad value. The nullstr setting keeps blanks as '' (empty text).
    """
    for path in sorted(RAW_FOLDER.glob("*.csv")):
        con.execute(
            f"""
            CREATE TABLE raw_{path.stem} AS
            SELECT * FROM read_csv(?, header = true, delim = ',',
                                   all_varchar = true, nullstr = '<no null text>')
            """,
            [str(path)],
        )


def run_sql_file(con, file_name):
    con.execute((SQL_FOLDER / file_name).read_text(encoding="utf-8"))


def connect_in_memory():
    """Open a temporary database that disappears when the script ends."""
    return duckdb.connect()


def connect_new_file():
    """Start a fresh project database, replacing the old one.

    This is safe because the database is always rebuilt from the raw files.
    """
    DATABASE_FILE.unlink(missing_ok=True)
    return duckdb.connect(str(DATABASE_FILE))


def markdown_table(con, query):
    """Turn a query result into a Markdown table."""
    result = con.execute(query)
    headings = [column[0] for column in result.description]
    lines = ["| " + " | ".join(headings) + " |", "|" + "---|" * len(headings)]
    for row in result.fetchall():
        cells = ["" if value is None else f"{value:,}" if not isinstance(value, str) else value for value in row]
        lines.append("| " + " | ".join(cells) + " |")
    return "\n".join(lines)
