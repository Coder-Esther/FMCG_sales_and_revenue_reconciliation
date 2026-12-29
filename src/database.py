"""Shared helpers for loading the raw files and running SQL files."""

from pathlib import Path

import duckdb

PROJECT = Path(__file__).resolve().parent.parent
RAW_FOLDER = PROJECT / "data" / "raw"
SQL_FOLDER = PROJECT / "sql"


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
