#!/usr/bin/env python3
"""Summarize Mull's Elements report, retaining uncovered and surviving mutants."""

import argparse
from collections import Counter
import json
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("report", type=Path)
    args = parser.parse_args()
    report = json.loads(args.report.read_text())
    rows = ["| File | Killed | Timeout | Survived | Uncovered | Total | Mull kill score | Detected with timeout |",
            "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
    survivors = []
    for name, entry in sorted(report["files"].items()):
        counts = Counter(mutant["status"] for mutant in entry["mutants"])
        total = sum(counts.values()) - counts["Ignored"] - counts["CompileError"]
        detected = counts["Killed"] + counts["Timeout"]
        score = f"{100 * detected / total:.2f}%" if total else "n/a"
        kill_score = f"{100 * counts['Killed'] / total:.2f}%" if total else "n/a"
        name = name.removeprefix(str(Path(__file__).resolve().parents[2]) + "/")
        rows.append(f"| {name} | {counts['Killed']} | {counts['Timeout']} | {counts['Survived']} | "
                    f"{counts['NoCoverage']} | {total} | {kill_score} | {score} |")
        source = entry.get("source", "").splitlines()
        for mutant in entry["mutants"]:
            if mutant["status"] not in ("Survived", "NoCoverage"):
                continue
            line = mutant["location"]["start"]["line"]
            survivors.append(dict(file=name, line=line, column=mutant["location"]["start"]["column"],
                                  status=mutant["status"], mutator=mutant.get("mutatorName"),
                                  replacement=mutant.get("replacement"),
                                  source=source[line - 1].strip() if 0 < line <= len(source) else ""))
    output = "\n".join(rows) + "\n"
    args.report.with_name("scores.md").write_text(output)
    args.report.with_name("survivors.json").write_text(json.dumps(survivors, indent=2) + "\n")
    print(output, end="")
    print("Raw report mutationScore:", report.get("mutationScore"))


if __name__ == "__main__":
    main()
