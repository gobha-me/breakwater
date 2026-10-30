#!/usr/bin/env python3
"""Exercise real export.sh rejections in an isolated project, before any build.

Run with Godot 4.7.2 on PATH or GODOT_BIN=/path/to/godot. No downloads, mocks,
installed templates, or existing upload archives are used or modified.
"""

import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def main():
    repo = Path(__file__).resolve().parents[2]
    build = repo / "build"
    build.mkdir(exist_ok=True)
    godot = shutil.which(os.environ.get("GODOT_BIN", "godot"))
    assert godot, "Godot 4.7.2 is required (set GODOT_BIN)"
    with tempfile.TemporaryDirectory(prefix="export-negative.", dir=build) as temporary:
        root = Path(temporary)
        script = root / "project/tools/export.sh"
        script.parent.mkdir(parents=True)
        shutil.copy2(repo / "tools/export.sh", script)
        env = os.environ.copy()
        env.update(GODOT_BIN=godot, XDG_DATA_HOME=str(root / "data"),
                   BREAKWATER_CACHE=str(root / "cache"))

        def rejects(args, reason, code):
            result = subprocess.run([str(script), *args], env=env, text=True,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    timeout=30, check=False)
            assert result.returncode == code, result.stdout
            assert reason in result.stdout, result.stdout
            print("PASS:", " ".join(args), "rejects", reason)

        rejects(["--unknown"], "usage:", 2)
        templates = root / "data/godot/export_templates/4.7.2.stable"
        templates.mkdir(parents=True)
        (templates / "linux_release.x86_64").write_bytes(b"invalid template fixture")
        (templates / "version.txt").write_text("4.6.stable\n")
        rejects(["--check"], "export template version does not match", 2)
        shutil.rmtree(root / "data")

        cache = root / "cache"
        cache.mkdir()
        tpz = "Godot_v4.7.2-stable_export_templates.tpz"
        expected = hashlib.sha512(b"verified download fixture").hexdigest()
        (cache / "SHA512-SUMS.txt").write_text(f"{expected}  {tpz}\n")
        (cache / tpz).write_bytes(b"corrupt download fixture")
        archive = root / "project/build/export/breakwater-linux-x86_64.zip"
        archive.parent.mkdir(parents=True, exist_ok=True)
        archive.write_bytes(b"stale upload fixture")
        checksum = Path(str(archive) + ".sha256")
        checksum.write_text("stale checksum fixture\n")
        rejects(["--itch"], "FAILED", 1)
        assert not archive.exists(), "failed export retained a stale upload ZIP"
        assert not checksum.exists(), "failed export retained a stale checksum"
        print("PASS: failed packaging removes the stale ZIP and checksum")


if __name__ == "__main__":
    main()
