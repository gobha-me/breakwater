#!/usr/bin/env python3
"""Adversarial tests of the exact export script; only dependencies are fixtures."""

import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from base_product import product_is_base

ROOT = Path(__file__).resolve().parents[2]
CASES = ["download_failure", "bad_checksum", "missing_checksum", "bad_archive",
         "configure_failure", "build_failure", "export_failure", "missing_godot",
         "unknown_argument", "missing_artifact", "empty_artifact", "crashed_check", "script_error_check"]
KNOWN = {"unknown_argument", "missing_artifact", "empty_artifact", "crashed_check", "script_error_check"}


class ExportContract(unittest.TestCase):
    def setUp(self):
        scratch = ROOT / "build/s3/export-fixtures"
        scratch.mkdir(parents=True, exist_ok=True)
        self.temp = tempfile.TemporaryDirectory(prefix="export-", dir=scratch)
        self.addCleanup(self.temp.cleanup)
        self.path = Path(self.temp.name)
        (self.path / "tools").mkdir()
        # The unit under test is copied verbatim, with no substituted logic.
        shutil.copyfile(ROOT / "tools/export.sh", self.path / "tools/export.sh")
        self.assertEqual((ROOT / "tools/export.sh").read_bytes(),
                         (self.path / "tools/export.sh").read_bytes())
        self.bin = self.path / "deps"
        self.bin.mkdir()
        self.cache = self.path / "cache"
        self.cache.mkdir()
        self.templates = self.path / "data/godot/export_templates/4.7.2.stable"
        self.templates.mkdir(parents=True)
        (self.templates / "linux_release.x86_64").write_text("preinstalled-template-fixture")
        self.calls = self.path / "calls.log"
        self.env = os.environ.copy()
        self.env.update(PATH=str(self.bin) + os.pathsep + os.defpath,
                        BREAKWATER_CACHE=str(self.cache), XDG_DATA_HOME=str(self.path / "data"),
                        GODOT_BIN=str(self.bin / "godot"), S3_CALLS=str(self.calls))
        self.dependency("cmake", 'echo "cmake $*" >> "$S3_CALLS"\n'
                        'if [[ "$1" == --build ]]; then exit "${S3_BUILD_EXIT:-0}"; fi\n'
                        'exit "${S3_CONFIGURE_EXIT:-0}"\n')
        self.dependency("curl", 'echo "curl $*" >> "$S3_CALLS"\nexit 22\n')
        self.dependency("godot", 'echo "godot $*" >> "$S3_CALLS"\n'
                        'echo "export dependency failed" >&2\nexit 23\n')

    def dependency(self, name, body):
        path = self.bin / name
        path.write_text("#!/bin/bash\nset -eu\n" + body)
        path.chmod(0o755)

    def run_script(self, *args):
        result = subprocess.run(["bash", "tools/export.sh", *args], cwd=self.path,
                                env=self.env, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, timeout=10)
        print(result.stdout, end="")
        return result

    def no_template(self):
        (self.templates / "linux_release.x86_64").unlink()

    def cache_archive(self, checksum=None):
        name = "Godot_v4.7.2-stable_export_templates.tpz"
        archive = self.cache / name
        archive.write_bytes(b"deliberately invalid zip, not an export template")
        digest = checksum or hashlib.sha512(archive.read_bytes()).hexdigest()
        (self.cache / "SHA512-SUMS.txt").write_text(f"{digest}  {name}\n")

    def assert_no_build(self):
        calls = self.calls.read_text() if self.calls.exists() else ""
        self.assertNotIn("cmake", calls, "download/verification failure must stop before build")

    def test_download_failure(self):
        self.no_template()
        self.assertNotEqual(self.run_script().returncode, 0)
        self.assert_no_build()

    def test_bad_checksum(self):
        self.no_template()
        self.cache_archive("0" * 128)
        self.assertNotEqual(self.run_script().returncode, 0)
        self.assert_no_build()
        self.assertFalse((self.templates / "linux_release.x86_64").exists())

    def test_missing_checksum(self):
        self.no_template()
        self.cache_archive()
        (self.cache / "SHA512-SUMS.txt").write_text("unrelated checksum entry\n")
        self.assertNotEqual(self.run_script().returncode, 0)
        self.assert_no_build()

    def test_bad_archive(self):
        self.no_template()
        self.cache_archive()
        self.assertNotEqual(self.run_script().returncode, 0)
        self.assert_no_build()

    def test_configure_failure(self):
        self.env["S3_CONFIGURE_EXIT"] = "64"
        self.assertEqual(self.run_script().returncode, 64)
        self.assertNotIn("--build", self.calls.read_text())
        self.assertNotIn("godot", self.calls.read_text())

    def test_build_failure(self):
        self.env["S3_BUILD_EXIT"] = "65"
        self.assertEqual(self.run_script().returncode, 65)
        self.assertNotIn("godot", self.calls.read_text())

    def test_export_failure(self):
        result = self.run_script()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("export dependency failed", result.stdout)

    def test_missing_godot(self):
        self.env["GODOT_BIN"] = str(self.path / "missing-godot")
        result = self.run_script()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("missing-godot", result.stdout)

    def test_unknown_argument(self):
        result = self.run_script("--not-a-real-export-option")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.calls.exists(), "invalid arguments must fail before downloads/builds")
        self.assertRegex(result.stdout.lower(), "usage|unknown|invalid")

    def test_missing_artifact(self):
        self.dependency("godot", 'exit 0\n')
        self.assertNotEqual(self.run_script().returncode, 0,
                            "an exporter that produced no artifact must not report success")

    def test_empty_artifact(self):
        self.dependency("godot", ': > build/export/breakwater.x86_64\n')
        self.assertNotEqual(self.run_script().returncode, 0,
                            "an empty, nonexecutable artifact must not report success")

    def check_fixture(self, *, crash):
        logs = self.path / "tests/logs"
        logs.mkdir(parents=True)
        source = ROOT / "tests/logs/win-seed20.log"
        shutil.copyfile(source, logs / source.name)
        shutil.copyfile(source.with_suffix(".hashes"), logs / "win-seed20.hashes")
        final = [line.split()[2] for line in source.with_suffix(".hashes").read_text().splitlines()
                 if line.startswith("end ")][-1]
        artifact = self.path / "failed-runtime"
        artifact.write_text("#!/bin/bash\n" + f"echo 'outcome won, hash {final}'\n" +
                            ("exit 17\n" if crash else "echo 'SCRIPT ERROR: broken exported script'\nexit 0\n"))
        artifact.chmod(0o755)
        self.env["S3_RUNTIME"] = str(artifact)
        self.dependency("godot", 'cp "$S3_RUNTIME" build/export/breakwater.x86_64\n')
        result = self.run_script("--check")
        self.assertNotEqual(result.returncode, 0,
                            "--check must reject runtime failure even after a matching hash was printed")

    def test_crashed_check(self):
        self.check_fixture(crash=True)

    def test_script_error_check(self):
        self.check_fixture(crash=False)


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("--case", choices=CASES, required=True)
    parser.add_argument("--expect-base-failure", action="store_true")
    args = parser.parse_args()
    result = unittest.TextTestRunner(verbosity=2).run(ExportContract("test_" + args.case))
    if result.errors:
        return 2
    if result.wasSuccessful():
        return 0
    if args.expect_base_failure and args.case in KNOWN:
        if not product_is_base(export_only=True):
            print("FAIL changed export script: base XFAIL classification is disabled")
            return 1
        print("XFAIL issue 8: export_" + args.case)
        return 77
    return 1


if __name__ == "__main__":
    sys.exit(main())
