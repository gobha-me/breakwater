#!/usr/bin/env python3
"""Build through the real export entrypoint, then independently verify the artifact."""

import fcntl
import os
from pathlib import Path
import re
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[2]
ERRORS = re.compile(r"SCRIPT ERROR|^ERROR|leaked at exit|Leaked instance", re.M)


def main():
    output = ROOT / "build/s3/export-real"
    output.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env.update(CMAKE_BUILD_PARALLEL_LEVEL="2", BREAKWATER_CACHE=str(output / "cache"),
               XDG_DATA_HOME=str(output / "data"), XDG_CONFIG_HOME=str(output / "config"),
               XDG_CACHE_HOME=str(output / "xdg-cache"), GODOT_BIN="/usr/local/bin/godot")
    cores = Path(env.get("BW_S3_CORES", str(ROOT / "build/s3/cores")))
    cores.mkdir(parents=True, exist_ok=True)
    command = ["bash", str(ROOT / "tools/export.sh"), "--check"]
    try:
        with (output / "export.log").open("w") as log:
            result = subprocess.run(command, cwd=cores, env=env, stdout=log,
                                    stderr=subprocess.STDOUT, timeout=3600)
        if result.returncode:
            print("FAIL real export entrypoint:", result.returncode, output / "export.log")
            return 1
        binary = ROOT / "build/export/breakwater.x86_64"
        if not binary.is_file() or not os.access(binary, os.X_OK) or binary.stat().st_size < 1024:
            print("FAIL export did not produce an executable desktop build")
            return 1
        for fixture in sorted((ROOT / "tests/logs").glob("*.log")):
            records = fixture.with_suffix(".hashes").read_text().splitlines()
            expected = [line.split()[2] for line in records if line.startswith("end ")][-1]
            outcome = [line.split()[1] for line in records if line.startswith("outcome ")][0]
            result = subprocess.run([str(binary), "--headless", "--audio-driver", "Dummy", "--",
                                     "--autoplay=" + str(fixture)], cwd=cores, env=env, text=True,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180)
            (output / (fixture.stem + ".log")).write_text(result.stdout)
            if (result.returncode or ERRORS.search(result.stdout) or
                    not re.search(rf"^autoplay: \d+ commands, outcome {outcome}, hash {expected}$",
                                  result.stdout, re.M)):
                print("FAIL standalone artifact replay:", fixture.name, "exit", result.returncode)
                return 1
            print("PASS standalone artifact replay:", fixture.name, outcome, expected)
    except (OSError, subprocess.TimeoutExpired) as error:
        print("FAIL real export:", error)
        return 2
    return 0


if __name__ == "__main__":
    lock_dir = ROOT / "build/s3"
    lock_dir.mkdir(parents=True, exist_ok=True)
    with (lock_dir / "product-experiment.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        sys.exit(main())
