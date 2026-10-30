# Independent S3 behavior tests

Agent: Codex (gpt-6.1-sol) via Projects Lead

Base: `412d9cbbe92d74fa5bfda0915e2c961303643273`. Resumed aggregate branch:
`tests/fix-pass` at `54c5431c6d3cd18688f56208b5b572a5307fc577`.
This session uses only the current worktree, base, own run directory and the
read-only QA baseline. No fix branches or other worktrees are consulted.
No forge writes; `forge-actions.log` contains `local-only run, no forge writes`.
All issue/PR numbers are **none**. Attribution uses the model supplied by the
Projects Lead; no model-version inference was made.

## Restoration audit

The restored Python and shell helpers parse successfully. C++ builds, sanitizer
and GCC tests, and GDScript lint/scene validation pass with known base assertions
explicitly classified as expected failures. Product files match base. The only
changes from base are in `tests/`, new `game/tests/s3*` scripts/UIDs, and this report.
The QA baseline's entire SHA256SUMS verifies without changes.
Build directories, mutation logs, cores and pending-forge drafts were not
restored. Historical report copies are retained in the run directory, but their
missing artifacts are not used as fresh evidence. The OOM-interrupted Mull run
is discarded and is not evidence. A completely fresh run completed under
`mutants/mull-resume-fresh/` (exit 1, surviving mutants retained); its log is `mutants/mull-resume-fresh.log`.
A second full fresh measurement and a focused seed follow-up are complete;
their distinct scopes and per-file results are recorded below.

Installed versions checked directly: Godot `4.7.2.stable.official.ed1daf0bf`,
Mull `0.35.0` (LLVM `20.1.2`), Clang `20.1.8`, GCC `14.2.0`,
clang-format `20.1.8`. Frontend: `/usr/lib/mull-ir-frontend-20`.
Core limit remains unlimited. The core pattern is `core`; mutation/test
processes run with cwd in the run's `cores/` where possible. Builds and Mull
use at most two workers; heavy runs are sequential. No system-wide install.

## Contracts

Strict assertions are preserved. Known defects have CTest label
`expected-failing-on-base` and return skip code 77 only after a nonempty,
completed assertion verdict. Infrastructure failures are hard failures. Base
classification additionally checks recorded product SHA256s; changed product
code is always evaluated strictly. Set
`-DBREAKWATER_S3_EXPECT_BASE_FAILURES=OFF` for strict behavior on base as well.
The deliberately malformed config's exact expected parser diagnostic is the
only accepted engine error. Real recovery remains mandatory.

| Item | Contracts | Fresh validation |
| --- | --- | --- |
| 1 | At least 60 visible raised tops over three seeds, matching hover/click coordinates, and a real move. Actual triangle meshes independently reject obscured fixture points. | Strict FAIL: 14/160 assertions; XFAIL on base. |
| 2 | Real press/release events in one frame and during movement/enemy playback; preserve selection/action order and avoid duplicate end turn. | Same-frame Tab passes and has a causal removal kill; five action/playback cases fail strictly on base. |
| 3 | Actual green legal-move pixels on reachable raised grass under GL3. | Original seed-20 control passes. Broader three-seed/all-engineer GL3 fixture has one marginal failure: seed 21 engineer 1, tile (4,5), 12/49 pixels against unchanged 25% threshold; explicitly XFAIL on base. Unit/board triangle meshes audit visibility; no missing fixture or engine errors. |
| 4 | Open sea and late-tide flooded interiors retain blue under GL3. | Strict FAIL: 0/16 blue sea samples and 0/12 flooded interiors; XFAIL on base. |
| 5 | Real blocked shove produces explanatory text or visible recoil; core collision event ordering and damage are exact. | Core passes all three blockers; real visual fixture applies shove and stays stationary but feedback assertion fails; XFAIL on base. |
| 6 | All column boundaries crossed in both directions; GL3 pixels reject a continuous light centre stripe. | Core passes; GL3 flat-light-stripe assertion fails; XFAIL on base. |
| 7 | Real hints and acted engineer state; visible explanation links ring/halo/circle with acted/spent/done/stunned state. | Real engineer reaches DONE, explanation assertion fails; XFAIL on base. |
| 8 | Actual desktop export plus independent standalone replays; thirteen dependency/failure fixtures run exact script bytes. | Eight failure fixtures pass, five expose false success and are XFAIL on base. Real desktop export and independent standalone replays PASS for all three committed missions; no web build claimed. |
| 9 | Visible title/intro/story and skip/start control; real transition preserves turn 1. | Missing title/control assertions fail; base has no implementation to remove for a causal mutation. |
| 10 | Start/settings/quit, Escape pause and Resume, paused commands discarded, real process Quit, real fullscreen toggle, fresh-process persistence and corrupt config recovery. | All six cases fail strictly. Missing controls prevent deeper persistence/quit/fullscreen paths from executing on base. No absent UI removal-mutant proof is claimed. |

No product seam was added or mocked. UI tests find visible controls and the real
mission recursively. Missing implementations are asserted, not replaced by fake
controls. The inability to remove absent UI code is an explicit mutation
coverage limitation. The UI config fixtures currently use user://settings.cfg.
Because base has no settings implementation, the final implementation must identify its config path
for this corruption fixture; no product seam was introduced.
No pre-S3 assertions or committed golden images are edited.
Restored S3-only refinements are retained: C++ initializer/const fixes, correct
scene cleanup/import prerequisites, independent picking visibility fixtures,
blocked feedback accepting recoil or explanatory text, real hints and acted
state, Apply/Save plus the real fullscreen boolean, paused-command checks after
Resume, and a flat-stripe seam check alongside the white-stripe assertions.
The restored intro test removed an arbitrary 80-character prose minimum because
the issue permits a title frame; visible title/control/transition/turn checks
remain mandatory. No pre-S3 assertion or committed golden was changed.
A new aggregate-only rendering fixture covers all three engineers over seeds 20,
19 and 21. Its independent unit/board triangle-mesh visibility mask removes
obscured samples; two initial raw pixel shortfalls disappear after this fixture
audit. The remaining 12/49 shortfall is marginal and is recorded as such, not
asserted to be conclusive proof of the original report. The existing 25% colour
threshold and minimum tile count remain unchanged.
A final harness refinement replaces the same-frame action fixture's premature
animation-active precondition with a process-frame equality check. Animation
cases retain their animation-active assertion; exact command logs and state
hashes remain unchanged. Stable idle requires three frames, so a queued command
starting just after playback cannot evade the final checks. This assertion
change corrects event-dispatch timing; the strict behavior failures remain.
The final S3 rerun passed with no unexpected failures across 34 cases (23
explicit XFAILs, 73.47s), and all available GDScript mutations were revalidated.
The helper correction is committed as `1dd93db`.
New aggregate-only assertions also require paused Tab to preserve the selected
engineer during pause and after Resume; no existing assertion was weakened.
The restored item-10 branch remains at its recorded head and does not yet
contain these two additional selection checks.

## Fresh local CI

Read `.github/workflows/ci.yml` and ran the unchanged `tools/check.sh` with build
concurrency two, CTest concurrency one, and the test-only two-worker tidy wrapper.
CMake 3.28.3 and default clang++ 20.1.8 were checked directly.

| Gate | Fresh result |
| --- | --- |
| C++ format and gdtoolkit 4.5.0 format/lint | PASS |
| ASan+UBSan CTest | 92 tests, no unexpected failures; five explicit base export XFAILs; 90.00s |
| GCC CTest | 92 tests, no unexpected failures; five explicit base export XFAILs; 25.50s |
| Dev CTest | 113 tests, no unexpected failures; 23 explicit base XFAILs; 109.66s |
| clang-tidy | PASS, no new suppressions |
| Replay | 16/16 identical under Clang/GCC debug/release |
| Seed proof | 990 proven with replayed witnesses, 10 rejected, 0 mismatches |
| Godot smoke/autoplay/injected input | PASS, including campaign score 1210, saved mission hashes, and saved campaign score 470 |
| Default golden | FAIL: Vulkan lacks VK_KHR_surface; capture rejects engine errors after GL3 fallback |
| Explicit GL3 golden | FAIL: 868131 pixels differ, 94.198%, limit 0.020%; original golden unchanged |

Full CI is **not green**. No workflow/build-script edits, error bypasses or
re-blessing were used. Evidence: `build/s3/check-resume.log`,
`build/s3/golden-default-capture.log`, `build/s3/golden-gl3-resume.log`, and run
`local-ci-result.json` (tools/check.sh exit 2, exact start/end times and limits).
Actual GL3 renderer: Mesa 25.2.8 llvmpipe, LLVM 20.1.2, official Godot 4.7.2.
The immutable QA capture used Mesa 25.0.7/LLVM 19.1.7.

## Fresh GDScript mutation evidence

`mutants/gdscript-summary.json` and final `mutants/gdscript-final.log` record all
20 scene cases: two causal kills (same-frame Tab and GL3 move marks), eleven
strict failures already present on base, and seven unavailable removal-mutant
seams (absent menu/story/settings implementations). This is **not** claimed as
20 causal kills. Each available mutation has its original/mutated logs, captures
and mutation.diff. All thirteen changed-product classification probes return
strict exit 1 with --expect-base-failure, never base skip code 77. Final
format/lint passes (`build/s3/gdlint-final.log`); strict verdicts and counts are
also retained in run `regression-verdicts.json`. No script or
engine infrastructure failures occurred. Each product file was restored using
git checkout; the main test changes were committed as a0616a0 and timing correction as
1dd93db after restoration. The final seed-only follow-up is committed as bea44a9 and recorded separately.

## Real desktop export

The actual tools/export.sh --check succeeds. The independent verifier also
runs the executable on all three mission logs and checks actual exit status,
engine/script errors, outcome and final hash. All three pass, including the
win hash ae9b89fa8e40302c and both committed loss hashes. Evidence:
`build/s3/export-real/export.log`, its three standalone replay logs, and
`build/s3/export-artifact-resume.log`. Artifact checksums are retained in run
`mutants/export-artifact.SHA256SUMS`; the build contains breakwater.x86_64 and
its required release extension shared library. Official templates were
SHA512-verified and extracted under build/s3/export-real, never installed
system-wide. This validates Linux desktop, not a web export.

## Core dumps

Core limit remains unlimited. The fresh baseline produced 53 mutation dumps,
50,319,360 bytes, all in run `cores/`. `cores/mutation-backtrace.txt` shows a
representative SIGABRT from the mutated index_of bounds assertion during real
board setup. These are mutation kills; unmutated sanitizer/GCC/dev tests pass.
The corresponding baseline binary is saved under `mutants/mull-resume-fresh/`.
The final inventory is `cores/inventory.json`: 111 dumps, 105,402,368 bytes.
The new tokenizer bounds mutant triggers SIGSEGV specifically in the guarded
view test; its captured fatal-condition output is
`mutants/mull-resume-final/guard-page-kill.log`. No unmodified test crashes.
No core limit was lowered or core disabled.

## Fresh C++ mutation baseline

Mull 0.35.0, Clang 20, mull-ir-frontend-20, C++23 and cxx_all; two workers.
The repository defines no minimum score. No threshold was lowered. Every run
preserves Mull's exit 1 when survivors remain. Full CTest runs separately.
Per-mutant execution excludes only [soak], broad seed-witness search and the
expensive solver determinism case; focused solver behavior remains included.
All five core implementation files are included in the full measurements.

Two complete fresh full-core measurements:

- `mutants/mull-resume-fresh/1793390311.json` and matching SQLite: 616
  candidates, 524 killed, 29 timeout, 37 survived, 26 uncovered; 85.06% raw
  killed/total (Mull integer score 85), 89.77% including timeout; 29m44.6s.
- `mutants/mull-resume-final/1793393926.json` and matching SQLite: 623
  candidates, 534 killed, 27 timeout, 35 survived, 27 uncovered; 85.71% raw
  killed/total (Mull integer score 85), 90.05% including timeout; 21m23.7s.
  Unmutated focused run: 59,233 assertions in 69 cases, PASS.

Matching IDs show five former survivors now killed: RNG rejection subtraction,
RNG exact-threshold equality, offered-seed upper bound, high-byte FNV shift and
tokenizer end-of-view bounds. Two former timeouts now fail assertions. All 524
original kills remain kills. Runtime next_offered coverage adds seven newly
measurable candidates, so the denominators differ; no gain is attributed solely
to the raw percentage. `mutants/mull-resume-final/matched-transitions.json`
retains the exact comparison.

The newly discovered seed candidates prompted runtime rejected-seed skip checks
(34/35 to 36, 978 to 980, and normal 998 to 999). The dedicated follow-up
`mutants/mull-seeds-followup/1793394130.json` and SQLite tests seeds.hpp with
cxx_all: 8 killed, 1 timeout, 1 survived, 0 uncovered, raw 80.00%, 90.00%
including timeout; 1m7.5s. It kills two newly discovered survivors and the
previously uncovered loop-increment mutant. The remaining < versus <= loop
bound is equivalent here: with only ten rejected seeds, a successor is found
long before iteration 1000. No test mocks the rejected set to force a kill.

The focused report also retains 26 untargeted NoCoverage records because
--include-not-covered is enabled; its overall integer score 22 is not a full
core score. Its seed row alone supersedes the seed row of the full measurement.
Commands/config: run `mull-seeds-followup.sh` and
`mutants/mull-seeds-followup.yml`. This scope is explicit rather than presented
as a third full-core run. Final seed assertions PASS under ASan, GCC, and dev CTest; format and
clang-tidy PASS, with no suppressions added. Evidence: build/s3/check-seed-followup.log.
The seed follow-up is committed as bea44a9.

Latest per-file baseline below uses the second full-core report, except the
seed row uses the dedicated follow-up. The calculated combined per-file totals
are 537/623 killed (86.20%), 27 timeout, 33 survived, 26 uncovered; including
timeout 90.53%. This calculation is not another Mull-reported full run.

| File | Fresh baseline killed/total | Full follow-up killed/total | Latest killed/total (score) | Timeout | Survived | Uncovered |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| core/include/breakwater/board.hpp | 16/20 | 16/20 | 16/20 (80.00%) | 0 | 0 | 4 |
| core/include/breakwater/reach.hpp | 19/19 | 19/19 | 19/19 (100.00%) | 0 | 0 | 0 |
| core/include/breakwater/rng.hpp | 13/22 | 15/22 | 15/22 (68.18%) | 7 | 0 | 0 |
| core/include/breakwater/seeds.hpp | 1/3 | 5/10 | 8/10 (80.00%) | 1 | 1 | 0 |
| core/src/board.cpp | 52/56 | 52/56 | 52/56 (92.86%) | 4 | 0 | 0 |
| core/src/campaign.cpp | 54/58 | 54/58 | 54/58 (93.10%) | 1 | 0 | 3 |
| core/src/fnv.hpp | 8/10 | 9/10 | 9/10 (90.00%) | 1 | 0 | 0 |
| core/src/log.cpp | 80/108 | 83/108 | 83/108 (76.85%) | 11 | 2 | 12 |
| core/src/mission.cpp | 243/254 | 243/254 | 243/254 (95.67%) | 1 | 3 | 7 |
| core/src/solver.cpp | 38/66 | 38/66 | 38/66 (57.58%) | 1 | 27 | 0 |

Evidence includes each run's scores.md, survivors.json, base-test.log, profile
and complete JSON/SQLite output. The focused follow-up's whole-core baseline
profile reports 98.87% line coverage (`mutants/mull-seeds-followup/llvm-coverage.txt`).
Individual NoCoverage records remain in the denominator even where LLVM records
execution elsewhere on the source statement. No mutant is silently excluded.
The OOM-interrupted run is never reused or cited.

Survivor investigation adds exact RNG boundary fixtures, runtime offered seed
bounds/skips, identical-board identities for all eight seed bytes, and the
Linux guard page. The initializer in number<T> is overwritten on success and
unobservable on failure. The approach_town sentinel 42 exceeds maximum 8x8
Manhattan distance 14. Changing > to >= after a priority-inequality guard is
equivalent. Solver reserve capacity changes storage only; private ranking,
performance and potential bounds survivors remain open without assertions on
private weights or allocation details.

Four source probes independently detect loss-initializer changes, campaign
insertion removal, solver insertion removal and FNV shift reversal. Every base
probe returns 0; every planted source mutant returns 42 with a real assertion
failure, then git checkout and rebuild restore the file. Evidence:
mutants/cpp-source-probes/summary.json and each mutation.diff/base.log/mutant.log.
The new high-byte test also kills the actual FNV IR mutant in the full follow-up.
The remaining source/IR discrepancies are open; source-probe kills are not
substituted for Mull results or used to remove surviving candidates.

## Local per-item branches and drafts

The ten restored focused branches were created from base in the earlier test
author session. This session verified only their head metadata, never reading
another branch tree. Fresh CI and Mull evidence are for the aggregate worktree;
separate branch-snapshot CI was not rerun. New boundary contracts, expanded
rendering fixtures and timing/pause refinements are aggregate-only follow-ups.
No row is claimed as separately green. Each item's mutation baseline is the
aggregate per-file C++ table above; GDScript proof is detailed separately.
All issue/PR numbers are **none**. Full CI remains blocked on golden rendering.

| Item | Local branch | Head SHA | Local CI / mutation / PR |
| --- | --- | --- | --- |
| 1 | `tests/s3-01-raised-picking` | `66d9a659161e942a8a65390a13e5bd3fc4f45e0e` | Aggregate gates as above; mutation baseline above; no PR |
| 2 | `tests/s3-02-queued-input` | `6c5c49d56500dd503d90dbe9f44de7908bc7206a` | Aggregate gates as above; mutation baseline above; no PR |
| 3 | `tests/s3-03-raised-marks` | `00eb4400c90fa0002311670294a6865ec3c854cd` | Aggregate gates as above; mutation baseline above; no PR |
| 4 | `tests/s3-04-gl3-water` | `11058f9c0987027f9d9d8e12dd89fbb425d619a9` | Aggregate gates as above; mutation baseline above; no PR |
| 5 | `tests/s3-05-blocked-shove` | `011ea1bb36e76107eb5ff71c6ce046e6daf6192d` | Aggregate gates as above; mutation baseline above; no PR |
| 6 | `tests/s3-06-column-seam` | `df400eb8dd3c042d02e8a51ed9ed7c3e262328ef` | Aggregate gates as above; mutation baseline above; no PR |
| 7 | `tests/s3-07-ring-help` | `3fe4053abdf4be2664da29b8f63c6d69c5dd68a5` | Aggregate gates as above; mutation baseline above; no PR |
| 8 | `tests/s3-08-export` | `17a1a645909bd3c2e44e99b69fdd0b9a3c02219f` | Aggregate gates as above; mutation baseline above; no PR |
| 9 | `tests/s3-09-intro` | `72968c063ac4d4afcdd28f260d980f86423b6fb9` | Aggregate gates as above; mutation baseline above; no PR |
| 10 | `tests/s3-10-menus-settings` | `be2eb76b17a33c6d2245b6f9b21a5eefa16a515f` | Aggregate gates as above; mutation baseline above; no PR |

Drafts: run `pending-forge/<branch>.md`, plus `pending-forge/tests-fix-pass.md`.
All bodies begin and end with `Agent: Codex (gpt-6.1-sol) via Projects Lead`.
The head receipt is pending-forge/item-heads.json. No forge writes occurred.

Agent: Codex (gpt-6.1-sol) via Projects Lead
