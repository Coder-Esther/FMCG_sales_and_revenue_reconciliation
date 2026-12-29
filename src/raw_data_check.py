"""Prove that the raw CSV files have not changed.

A SHA-256 fingerprint is a short code calculated from a file's bytes.
If one character in the file changes, the fingerprint changes too.

Save the fingerprints (done once, in stage 1):  python src/raw_data_check.py --save
Check the files against them:                   python src/raw_data_check.py
"""

import hashlib
import json
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parent.parent
RAW_FOLDER = PROJECT / "data" / "raw"
FINGERPRINT_FILE = PROJECT / "data" / "raw_fingerprints.json"


def get_fingerprints(folder=RAW_FOLDER):
    """Return {file name: fingerprint} for every CSV in the folder."""
    return {
        path.name: hashlib.sha256(path.read_bytes()).hexdigest()
        for path in sorted(folder.glob("*.csv"))
    }


def find_changes(saved, current):
    """List files that were changed, added or removed."""
    all_names = sorted(set(saved) | set(current))
    return [name for name in all_names if saved.get(name) != current.get(name)]


def main():
    current = get_fingerprints()

    if "--save" in sys.argv:
        if FINGERPRINT_FILE.exists():
            sys.exit("Fingerprints already exist. They should only be saved once.")
        FINGERPRINT_FILE.write_text(json.dumps(current, indent=2) + "\n")
        print(f"Saved fingerprints for {len(current)} files.")
        return

    saved = json.loads(FINGERPRINT_FILE.read_text())
    changes = find_changes(saved, current)
    if changes:
        sys.exit(f"Raw data has changed: {', '.join(changes)}")
    print(f"All {len(current)} raw files are unchanged.")


if __name__ == "__main__":
    main()
