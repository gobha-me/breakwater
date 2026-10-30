#!/usr/bin/env python3
"""Run strict scene assertions; explicitly classify known base assertion failures."""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

from base_product import product_is_base

ROOT = Path(__file__).resolve().parents[2]
CASES = json.loads(Path(__file__).with_name("cases.json").read_text())
ERRORS = re.compile(r"SCRIPT ERROR|^ERROR|S3 INFRASTRUCTURE|leaked at exit|Leaked instance", re.M)


def invoke(name, case, out, env, *, script_case=None, extra=()):
    godot = env.get("GODOT_BIN", "/usr/local/bin/godot")
    command = [godot, "--path", str(ROOT / "game"), "--audio-driver", "Dummy"]
    if case.get("render"):
        if not shutil.which("xvfb-run"):
            raise RuntimeError("render tests require xvfb-run; headless renders are not accepted")
        command = ["xvfb-run", "-a", "-s", "-screen 0 1280x720x24", *command,
                   "--display-driver", "x11", "--rendering-driver", "opengl3",
                   "--rendering-method", "gl_compatibility", "--resolution", "1280x720"]
    else:
        command.append("--headless")
    command += ["--script", "res://tests/" + case["script"], "--",
                "--s3-case=" + (script_case or name), "--s3-out=" + str(out)]
    if case["script"] != "s3_ui.gd":
        command.append("--no-hints")
    command.extend(extra)
    cores = Path(env.get("BW_S3_CORES", str(ROOT / "build/s3/cores")))
    cores.mkdir(parents=True, exist_ok=True)
    result = subprocess.run(command, cwd=cores, env=env, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=55)
    log = result.stdout
    (out / ((script_case or name) + ".log")).write_text(log)
    print(log, end="")
    diagnostics = log
    if name == "corrupt_settings":
        # This exact parser diagnostic is caused by the deliberately malformed
        # fixture. Recovery is still asserted through the real settings UI;
        # every other engine/script error remains an infrastructure failure.
        diagnostics = re.sub(
            r"^ERROR: ConfigFile parse error at user://settings.cfg:0: Unexpected EOF while parsing simple tag\.$",
            "S3 expected malformed-config diagnostic", diagnostics, flags=re.M)
    if ERRORS.search(diagnostics) or result.returncode not in (0, 1):
        raise RuntimeError(f"Godot infrastructure failure: exit {result.returncode}")
    if name == "quit_menu" and "S3 QUIT ARMED" in log and result.returncode == 0:
        return True
    final = re.search(r"^S3 (PASS|ASSERTION FAILED) \S+ checks=(\d+) failures=(\d+)$", log, re.M)
    if not final or int(final[2]) == 0:
        raise RuntimeError("missing final assertion verdict")
    if (result.returncode == 0) != (final[1] == "PASS"):
        raise RuntimeError("exit status disagrees with assertion verdict")
    return result.returncode == 0


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("--case", choices=CASES, required=True)
    parser.add_argument("--expect-base-failure", action="store_true")
    parser.add_argument("--output", type=Path, default=ROOT / "build/s3")
    args = parser.parse_args()
    name, case = args.case, CASES[args.case]
    out = args.output.resolve() / name
    out.mkdir(parents=True, exist_ok=True)
    user = out / "user-data"
    # Every test starts clean; the reload case explicitly shares its own data
    # between two processes. Never touch the player's actual settings.
    if user.exists():
        shutil.rmtree(user)
    env = os.environ.copy()
    env.update(XDG_DATA_HOME=str(user), XDG_CONFIG_HOME=str(out / "config"),
               XDG_CACHE_HOME=str(out / "cache"))
    if name == "corrupt_settings":
        cfg = user / "godot/app_userdata/Breakwater/settings.cfg"
        cfg.parent.mkdir(parents=True, exist_ok=True)
        cfg.write_text('[display\nfullscreen = "unterminated\x00\xff')
    try:
        passed = invoke(name, case, out, env)
        if passed and name == "settings_reload":
            log = (out / (name + ".log")).read_text()
            saved = re.search(r"S3 SETTINGS SAVED fullscreen=(true|false)", log)
            if not saved:
                raise RuntimeError("settings test did not declare the persisted mode")
            passed = invoke(name, case, out, env, script_case="settings_verify",
                            extra=("--s3-fullscreen=" + saved[1],))
    except (RuntimeError, subprocess.TimeoutExpired, OSError) as error:
        print(f"S3 INFRASTRUCTURE {name}: {error}", file=sys.stderr)
        return 2
    if passed:
        expected = case["xfail"] and args.expect_base_failure and product_is_base()
        print(f"{'XPASS' if expected else 'PASS'} {name}")
        return 0
    if args.expect_base_failure and case["xfail"]:
        if not product_is_base():
            print("FAIL changed product: base XFAIL classification is disabled")
            return 1
        print(f"XFAIL issue {case['issue']}: {name} (assertions remain strict)")
        return 77
    return 1


if __name__ == "__main__":
    sys.exit(main())
