"""Check the comparison with a tiny made-up key, so the real key is not needed."""

from compare_with_key import compare
from database import connect_in_memory
from run_cleaning import build_clean
from run_exceptions import build_exceptions
from run_payment_matching import build_payment_matching
from run_reconciliation import build_reconciliation
from run_sales_checks import build_sales_checks


def test_comparison_counts_found_missed_and_wrong(tmp_path):
    con = connect_in_memory()
    for build in [build_clean, build_sales_checks, build_payment_matching,
                  build_reconciliation, build_exceptions]:
        build(con)

    real = con.execute(
        "SELECT reference FROM exceptions WHERE exception_type = 'Delivery with no invoice' LIMIT 1"
    ).fetchone()[0]
    (tmp_path / "planted_errors.csv").write_text(
        "error_type,reference,kes_impact,explanation\n"
        f"Delivered but never invoiced,{real},1,real\n"
        "Delivered but never invoiced,DN-99999,1,made up\n"
    )
    compare(con, tmp_path)

    in_key, found, missed, wrong = con.execute(
        "SELECT in_key, found, missed, flagged_wrongly FROM key_summary "
        "WHERE error_type = 'Delivered but never invoiced'"
    ).fetchone()
    ours = con.execute(
        "SELECT count(*) FROM exceptions WHERE exception_type = 'Delivery with no invoice'"
    ).fetchone()[0]
    assert (in_key, found, missed, wrong) == (2, 1, 1, ours - 1)
