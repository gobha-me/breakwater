# Independent S3 behavior tests

Agent: Codex (via Projects Lead)

Base: `412d9cbbe92d74fa5bfda0915e2c961303643273`. Resumed checkpoint:
`1639f8de2f89831823a12316a1a2734f2a816889`. Aggregate branch: `tests/fix-pass`.
No other branch/worktree has been fetched, read, checked out or diffed. No forge
writes: `forge-actions.log` contains only `local-only run, no forge writes`.
All issue numbers below are supplied issue-list numbers; forge issue/PR numbers
are **none**. Per-item local branches/drafts and final heads are recorded at the
end when materialized directly from base through temporary indexes.

Only tests, test helpers, generated test UIDs, and this report are committed.
Product mutations are temporary experiments, restored with the required
`git checkout -- FILE`; no planted mutant is committed. No workflow or product
build script is edited. The only CMake wiring change is in `tests/CMakeLists.txt`,
explicitly included in the restored test-author scope.

## Behavior evidence on base

| Item | Strict contract and result | Mutation evidence / limitation |
| --- | --- | --- |
| 1 | Three seeds, at least 60 empty raised tops; hover/click coordinates and a real move. 14/160 coordinate assertions fail. An independent triangle-mesh visibility oracle confirms the tested centres are visible; pick boxes select neighbouring units. | Planted wrong-coordinate pick fails; already failing on base, not a causal kill. |
| 2 | Real press/release events: two Tabs in one frame, Z/Tab ordering, move/shove in one frame, Tab/shove during movement and enemy playback, Space skip without double-ending. Same-frame selection passes; five animation/action cases fail. | Same-frame Tab removal is a causal kill. Other planted key/action changes fail tests already failing on base. |
| 3 | GL3 framebuffer comparison requires green movement colour on nine reachable raised-grass tiles. Base passes, 17-23/49 changed pixels per tile. | Removing legal-move quads causes nine strict pixel failures (0/49 each), a causal kill on GL3. The reported base defect is not reproduced by this seed-20 fixture; no assertion is fabricated to force a failure. |
| 4 | Real GL3 pixels: open sea and late-tide flooded interiors retain blue. Base fails 0/16 sea and 0/12 flooded samples. | Forced white shader fails; already failing on base. |
| 5 | Real discovered collision (seed 1, engineer 1, east), stationary victim, command actually applies; message explaining block/bump/collision or visible horizontal recoil required. Core additionally asserts exact stationary shove and damage events for edge, unit and building blockers. | No feedback on base. Removed damage flash fails; already failing on base. |
| 6 | Core movement crosses every column boundary in both directions. GL3 rejects a long flat light stripe, while allowing normal dark grid gaps. Centre gap is anomalously uniform/light and fails. | Planted white centre strip fails; already failing on base. |
| 7 | Enable real hints, read/dismiss them, move and shove a real engineer into DONE, and inspect contextual help. A ring/halo/circle must be linked to acted/spent/done/stunned state in the same explanation. Base fails. | Disabling real hints fails; already failing on base. |
| 8 | Real Linux export and independent standalone replay PASS for all three committed missions. Thirteen dependency/failure fixtures run the exact export script bytes: eight pass and five expose false success (invalid option, missing artifact, empty artifact, failed runtime after a matching hash, script error after matching hash). | Export script is never mocked; only dependency failures are injected. Real export logs and artifact SHA256s retained. Desktop validated; no web build claimed. |
| 9 | Startup identifies Breakwater, provides a visible skip/start control, actually leaves the frame and preserves gameplay turn 1. Base lacks title/story controls and fails. | No intro implementation exists to remove meaningfully; mutation validation unavailable. |
| 10 | Main menu Start/Settings/Quit, pause blocks commands including queued commands after Resume, process really exits on Quit, real fullscreen-state change, fresh-process persistence, recovery from malformed config. All six cases fail on missing base controls. | Menu/pause/fullscreen implementations are absent; seven UI cases including item 9 lack meaningful removal-mutant validation. This is an explicit coverage limitation. |

All rendering contracts select `--rendering-driver opengl3 --rendering-method
gl_compatibility` under Xvfb and assert the actual renderer. Screenshots and logs
are in `build/s3/`; mutation runs retain their own captures under the run's
`mutants/`. QA baseline SHA256SUMS verified without modifying the baseline.
Current renderer is Godot 4.7.2 official, Mesa 25.2.8 llvmpipe (LLVM 20.1.2);
the read-only QA capture used Mesa 25.0.7/LLVM 19.1.7.

## Classification and testability

Assertions stay strict. A complete, nonempty assertion verdict is required
before a known base defect can return CTest skip code 77 and print XFAIL. Labels
are `s3`, `behavior`/`export`, and `expected-failing-on-base`. Infrastructure,
script errors, crashes and timeouts are hard failures. The one accepted engine
diagnostic is the exact ConfigFile parse error caused by the deliberately
malformed `corrupt_settings` fixture; real settings recovery is still required.

XFAIL classification also verifies SHA256s of the base product. Changed product
code fails strictly even when the base-failure option is enabled. A planted
animation-input mutant demonstrated exit 1 with `--expect-base-failure`, rather
than 77; its log is in `mutants/animation_key-mutant/classification-check/`.
`-DBREAKWATER_S3_EXPECT_BASE_FAILURES=OFF` enforces strict verdicts on base too.
An import fixture prepares actual assets before scene cases run. Empty/missing
resources cannot be classified as expected behavior failures.

No product seam was added. UI tests find visible captions and the real mission
recursively, permitting scene changes or a gameplay child. Missing UI code is
not replaced by fake controls. The mutation runner records unavailable tests
instead of inventing implementations or claiming causal kills.

## Local CI

Exact repository gates were executed with installed Clang 20/GCC 14/Godot
4.7.2, build parallelism 2, and the test-only two-worker clang-tidy wrapper.

| Gate | Result / evidence |
| --- | --- |
| C++ format, GDScript format and lint | PASS; rerun after harness edits. |
| ASan+UBSan CTest | 82/82, including five explicitly expected export assertions. |
| GCC CTest | 82/82, including five expected export assertions. |
| Dev CTest | 102/102, including 22 explicitly expected assertions. |
| clang-tidy | PASS after fixing const-correctness in the new test; no suppressions. |
| Replay | 16/16 identical across Clang/GCC debug/release. |
| Seed proofs | 990 offered seeds proven by replayed witnesses; 10 rejected, 0 mismatches. |
| Godot smoke/autoplay/injected input | PASS; missions, campaign, saved logs and saved campaign replay correctly. |
| `tools/check.sh` | Ran every gate; exited at the default golden capture. Vulkan lacks `VK_KHR_surface`; the capture gate rejects the resulting fallback errors. `build/s3/check.log`, `build/golden/capture.log`. |
| Explicit GL3 `tools/golden.sh` | Strict FAIL: 868131 pixels differ (94.198%, limit 0.020%). Golden unchanged. `build/s3/golden-gl3.log`. |
| Updated S3 driver/harness | 33/33 with 22 expected assertions, no infrastructure failures. `build/s3/ctest-s3-final-harness.log`. |
| Real desktop artifact | PASS; `build/s3/export-real/`, `build/s3/export-artifact-verdict.log`, run `mutants/export-artifact.SHA256SUMS`. |

The full local CI is **not green** because of the golden/rendering limitations.
No workflow edits, rendering bypasses or golden re-blessing were used.

## Mutation gate

Mull 0.35.0, frontend `/usr/lib/mull-ir-frontend-20`, Clang 20, C++23, `cxx_all`.
The repository defines no minimum score. Initial measurement completed: 616 candidates, 477 killed, 17 timed out,
44 survived and 78 marked uncovered. Raw Mull score: 77 (77.44% killed/total;
80.19% including timeouts). Final measurement is running after the new tests
and explicit coverage-profile correction. Mull keeps its nonzero
survivor exit; no score threshold is lowered. All five core implementation
files are included, and uncovered mutants are requested. Full CTest runs
separately; per-mutant execution excludes only `[soak]`, the broad seed-witness
search and the expensive solver determinism search. Focused solver cases remain.
Commands/config: `tests/s3/mull.sh`, `tests/s3/mull.yml`; initial execution log
`build/s3/mull-initial.log` and run `mutants/mull-initial/`.

Initial per-file scores (killed/total, including uncovered candidates):

| File | Initial score | Killed / total |
| --- | ---: | ---: |
| core/include/breakwater/board.hpp | 0.00% | 0/20 |
| core/include/breakwater/reach.hpp | 100.00% | 19/19 |
| core/include/breakwater/rng.hpp | 0.00% | 0/22 |
| core/include/breakwater/seeds.hpp | 0.00% | 0/3 |
| core/src/board.cpp | 92.86% | 52/56 |
| core/src/campaign.cpp | 93.10% | 54/58 |
| core/src/fnv.hpp | 0.00% | 0/10 |
| core/src/log.cpp | 74.07% | 80/108 |
| core/src/mission.cpp | 94.09% | 239/254 |
| core/src/solver.cpp | 50.00% | 33/66 |

The header zeroes are a measurement limitation, not evidence that the tests
never call those functions: independent LLVM coverage reports RNG and FNV at
100%, board.hpp at 96.30%, and every core .cpp above 95%. Supplying that merged
profile changes Mull's covered selection from 538 to 589 even before adding
tests. The reproducible wrapper now collects and passes an explicit profile.
Both measurements are retained; coverage-configuration gains will not be
misrepresented as test-only gains.

Survivor investigation produced six new behavior contracts in
`tests/test_s3_mutations.cpp`: exact end-of-unit ID rejection, preview isolation
with pending events, immediate loss after a cottage-razing pull, committed
start/turn replay hashes, a real backtracking solver certificate, and long
whitespace around replay records. The solver's seed-20 fixture explores rejected
branches, then must return a certificate every command of which really replays
to a win. Its budget is the published offered-seed proof budget.

Some survivors are equivalent within the contract: numeric initialization
before successful `from_chars` is overwritten; replacing an initial distance
sentinel with 42 still exceeds every 8x8 Manhattan distance; reserve capacity
does not change results; `>` versus `>=` after an explicit inequality guard
has the same result. Other heuristic/comparator survivors remain open rather
than being killed with assertions on private weights. A reported IR call-removal
at solver.cpp:146 does not remove vector insertion: both emitted variants still
contain that call. A real source insertion-removal probe fails an existing
solver assertion (exit 42). Its patch/output and the IR disassembly audit are
retained under `mutants/cpp-call-removal-probe/` and `mutants/solver-call-*`.
Source restoration and a normal dev rebuild passed afterwards. No survivor is
silently excluded from the score.

GDScript evidence: `mutants/gdscript-summary.json` and each case's `*-base/`,
`*-mutant/`, `mutation.diff` and strict output. Two causal kills: same-frame
selection and actual GL3 movement pixels. Other available mutants are honestly
classified as already failing on base. Missing UI mutation seams remain open.

## Assertion/golden changes and core dumps

No pre-S3 assertion or committed golden image is changed. Checkpoint S3 changes:
missing C++ designated initializer and const qualification fixed; scene cleanup
and import prerequisites corrected; pick fixtures independently audited for
mesh visibility, keeping coordinate assertions; blocked-shove feedback accepts
recoil as well as text; ring tests actually enable/update hints and enter the
acted state; fullscreen allows Apply/Save and also asserts the real fullscreen
boolean; pause checks for queued commands after Resume; intro's arbitrary
80-character prose minimum removed because the request also permits a title
frame, while title/control/real transition/turn assertions remain; seam's white
checks retained and a flat light-stripe check added. Base failures remain.

Core limit remains unlimited. The initial measured Mull invocation used the
worktree as cwd and emitted mutation assertion core dumps there; they were
relocated into the required run `cores/`, the partial run was stopped and its
log retained as `mutants/mull-interrupted-wrong-cwd.log`. The replacement run
and the reproducible wrapper use `cores/` as cwd. A representative backtrace
in `cores/mutation-backtrace.txt` shows the planted mutation violating
`Board::place`'s no-building precondition, ending in SIGABRT. These are mutation
kills, not crashes of the unmodified base tests. Final dump inventory will be
retained in `cores/` and summarized below. No core limits were lowered.

## Local per-item branches

Every commit below was written directly with parent 412d9cb using a temporary
Git index, then a create-only local ref write. No other branch or worktree was
read, checked out or diffed. The exact shared test content was validated in the
aggregate worktree. Separate branch-snapshot CI was not run under the prohibition
on using other branches. No PR/issue numbers exist. All rows share the aggregate
core mutation baseline and retain the golden/absent-UI limitations above.

| Item | Local branch | Head SHA | Local CI / PR |
| --- | --- | --- | --- |
| 1 | `tests/s3-01-raised-picking` | `66d9a659161e942a8a65390a13e5bd3fc4f45e0e` | Aggregate content validated; golden blocked / none |
| 2 | `tests/s3-02-queued-input` | `6c5c49d56500dd503d90dbe9f44de7908bc7206a` | Aggregate content validated; golden blocked / none |
| 3 | `tests/s3-03-raised-marks` | `00eb4400c90fa0002311670294a6865ec3c854cd` | Aggregate content validated; golden blocked / none |
| 4 | `tests/s3-04-gl3-water` | `11058f9c0987027f9d9d8e12dd89fbb425d619a9` | Aggregate content validated; golden blocked / none |
| 5 | `tests/s3-05-blocked-shove` | `011ea1bb36e76107eb5ff71c6ce046e6daf6192d` | Aggregate content validated; golden blocked / none |
| 6 | `tests/s3-06-column-seam` | `df400eb8dd3c042d02e8a51ed9ed7c3e262328ef` | Aggregate content validated; golden blocked / none |
| 7 | `tests/s3-07-ring-help` | `3fe4053abdf4be2664da29b8f63c6d69c5dd68a5` | Aggregate content validated; golden blocked / none |
| 8 | `tests/s3-08-export` | `17a1a645909bd3c2e44e99b69fdd0b9a3c02219f` | Aggregate content validated; golden blocked / none |
| 9 | `tests/s3-09-intro` | `72968c063ac4d4afcdd28f260d980f86423b6fb9` | Aggregate content validated; golden blocked / none |
| 10 | `tests/s3-10-menus-settings` | `be2eb76b17a33c6d2245b6f9b21a5eefa16a515f` | Aggregate content validated; golden blocked / none |

Draft issue and PR bodies are in run `pending-forge/<branch>.md`; the combined
draft is `pending-forge/tests-fix-pass.md`. Each body starts and ends with the
required agent attribution. Creation receipts: `pending-forge/item-heads.json`
and `pending-forge/item-branch-writes.log`. No forge writes occurred.

Agent: Codex (via Projects Lead), test author
