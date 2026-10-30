"""Expected failures apply only to the recorded base product, never changed code."""

import hashlib
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
HASHES = json.loads(Path(__file__).with_suffix(".json").read_text())


def product_is_base(*, export_only=False):
    selected = {"tools/export.sh": HASHES["tools/export.sh"]} if export_only else HASHES
    for name, expected in selected.items():
        path = ROOT / name
        if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            return False
    return True
