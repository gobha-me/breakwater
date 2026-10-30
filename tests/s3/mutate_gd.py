#!/usr/bin/env python3
"""Plant focused regressions, run strict real-scene tests, and restore product files."""

import argparse
import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[2]
CASES = json.loads(Path(__file__).with_name("cases.json").read_text())
INPUT = "game/scripts/play_input.gd"
TAB = ('KEY_TAB:\n\t\t\t\tcycle()', 'KEY_TAB:\n\t\t\t\tpass')
ACTION = ('shove_toward(dir)\n', 'shove_toward((dir + 1) % 4)\n')
MUTATIONS = {
    "raised_pick": (INPUT, 'return hits[0]["tile"] if not hits.is_empty() else Vector2i(-1, -1)',
                    'return Vector2i(-1, -1)'),
    "same_frame_keys": (INPUT, *TAB),
    "animation_key": (INPUT, *TAB),
    "enemy_phase_key": (INPUT, *TAB),
    "animation_action": (INPUT, *ACTION),
    "same_frame_action": (INPUT, *ACTION),
    "enemy_phase_action": (INPUT, *ACTION),
    "raised_move_gl3": (INPUT, '_marks.add_child(_quad(board.top_of(c), MOVE_COLOR, 0.7))', 'pass'),
    "raised_move_variants_gl3": (INPUT, '_marks.add_child(_quad(board.top_of(c), MOVE_COLOR, 0.7))', 'pass'),
    "water_gl3": ("game/shaders/water.gdshader",
                  'ALBEDO = mix(water.rgb, foam_color.rgb, foam * foam_color.a);',
                  'ALBEDO = vec3(1.0);'),
    "blocked_shove": ("game/scripts/main.gd", 'tween = units.tween_flash(id, e["value"])', 'tween = null'),
    "ring_explanation": ("game/scripts/hints.gd", 'enabled = on\n', 'enabled = false\n'),
    "column_seam_gl3": ("game/scripts/board_view.gd", '\t_build_water()\n',
                        '\t_build_water()\n'
                        '\tfor row in 8:\n'
                        '\t\tvar stripe := _box(Vector3(0.1, 0.02, 0.95))\n'
                        '\t\tvar level := mini(_mission.get_elevation(3, row), _mission.get_elevation(4, row))\n'
                        '\t\tstripe.position = Vector3(3.5, tile_top(level) + 0.02, row)\n'
                        '\t\tstripe.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED\n'
                        '\t\tadd_child(stripe)\n'),
}


def run(case, output, env, *, classify=False):
    command = [sys.executable, str(ROOT / "tests/s3/run.py"), "--case", case,
               "--output", str(output)]
    if classify:
        command.append("--expect-base-failure")
    result = subprocess.run(command, cwd=ROOT, env=env, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=125)
    (output / (case + ".txt")).write_text(result.stdout)
    return result.returncode


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("--run-dir", type=Path, required=True)
    parser.add_argument("--case", choices=CASES)
    parser.add_argument("--verify-base-classification", action="store_true")
    args = parser.parse_args()
    output = args.run_dir.resolve() / "mutants"
    output.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env["BW_S3_CORES"] = str(args.run_dir.resolve() / "cores")
    previous = output / "gdscript-summary.json"
    summary = json.loads(previous.read_text()) if args.case and previous.exists() else {}
    for case in ([args.case] if args.case else CASES):
        if case not in MUTATIONS:
            summary[case] = {"status": "unavailable: base has no menu/story implementation"}
            print(case, summary[case]["status"], flush=True)
            continue
        relative, old, new = MUTATIONS[case]
        path = ROOT / relative
        dirty = subprocess.check_output(["git", "status", "--porcelain", "--", relative], cwd=ROOT)
        if dirty:
            raise RuntimeError(f"refusing to overwrite product edits: {relative}")
        original = path.read_bytes()
        source = original.decode()
        if source.count(old) != 1:
            raise RuntimeError(f"mutation anchor is not unique: {case}")
        clean = output / (case + "-base")
        planted = output / (case + "-mutant")
        clean.mkdir(exist_ok=True)
        planted.mkdir(exist_ok=True)
        baseline = run(case, clean, env)
        classified = None
        try:
            path.write_text(source.replace(old, new))
            patch = subprocess.check_output(["git", "diff", "--", relative], cwd=ROOT)
            (planted / "mutation.diff").write_bytes(patch)
            mutated = run(case, planted, env)
            if args.verify_base_classification:
                check = planted / "classification-check"
                check.mkdir(exist_ok=True)
                classified = run(case, check, env, classify=True)
        finally:
            subprocess.run(["git", "checkout", "--", relative], cwd=ROOT, check=True)
            if path.read_bytes() != original:
                raise RuntimeError(f"restoration mismatch: {relative}")
        status = ("causal kill" if baseline == 0 and mutated == 1 else
                  "already failing on base; not a causal kill" if baseline == mutated == 1 else
                  "SURVIVED" if mutated == 0 else "INFRASTRUCTURE FAILURE")
        summary[case] = dict(status=status, baseline=baseline, mutant=mutated, file=relative)
        if classified is not None:
            summary[case]["base_classification_mutant"] = classified
            if classified != mutated:
                summary[case]["status"] = "INFRASTRUCTURE FAILURE"
        (output / "gdscript-summary.json").write_text(json.dumps(summary, indent=2) + "\n")
        print(case, status, flush=True)
    (output / "gdscript-summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    return int(any(row["status"] in ("SURVIVED", "INFRASTRUCTURE FAILURE") for row in summary.values()))


if __name__ == "__main__":
    lock_dir = ROOT / "build/s3"
    lock_dir.mkdir(parents=True, exist_ok=True)
    # An export must never package a temporarily planted product regression.
    with (lock_dir / "product-experiment.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        sys.exit(main())
