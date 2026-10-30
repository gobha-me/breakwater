#!/usr/bin/env python3
"""CTest setup fixture: import real assets before any S3 scene is instantiated."""

import os
from pathlib import Path
import re
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[2]


def main():
    generated = ROOT / "game/.godot"
    generated.mkdir(exist_ok=True)
    manifest = generated / "extension_list.cfg"
    entry = "res://bin/breakwater.gdextension"
    entries = manifest.read_text().splitlines() if manifest.exists() else []
    if entry not in entries:
        manifest.write_text("\n".join([*entries, entry]) + "\n")
    output = ROOT / "build/s3"
    output.mkdir(parents=True, exist_ok=True)
    cores = Path(os.environ.get("BW_S3_CORES", str(output / "cores")))
    cores.mkdir(parents=True, exist_ok=True)
    command = [os.environ.get("GODOT_BIN", "/usr/local/bin/godot"), "--headless", "--path",
               str(ROOT / "game"), "--audio-driver", "Dummy", "--import"]
    try:
        result = subprocess.run(command, cwd=cores, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, timeout=150)
    except (OSError, subprocess.TimeoutExpired) as error:
        print("S3 import infrastructure failure:", error)
        return 2
    (output / "import-fixture.log").write_text(result.stdout)
    if result.returncode or re.search(r"SCRIPT ERROR|^ERROR", result.stdout, re.M):
        print(result.stdout)
        return 2
    print("PASS S3 production assets imported")
    return 0


if __name__ == "__main__":
    sys.exit(main())
