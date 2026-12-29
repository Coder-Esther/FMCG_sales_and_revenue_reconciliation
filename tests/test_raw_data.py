"""Check that the raw data is complete and unedited."""

import json

from raw_data_check import FINGERPRINT_FILE, find_changes, get_fingerprints


def test_all_nine_files_are_present():
    assert len(get_fingerprints()) == 9


def test_raw_files_are_unchanged():
    saved = json.loads(FINGERPRINT_FILE.read_text())
    assert find_changes(saved, get_fingerprints()) == []


def test_a_one_character_edit_is_detected(tmp_path):
    # Uses a temporary file, so the real raw data is never touched.
    csv_file = tmp_path / "sales.csv"
    csv_file.write_text("amount\n100\n")
    before = get_fingerprints(tmp_path)

    csv_file.write_text("amount\n900\n")
    after = get_fingerprints(tmp_path)

    assert find_changes(before, after) == ["sales.csv"]
