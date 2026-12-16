# Independent S3 tests — work in progress

Agent: Codex (via Projects Lead)

Test-author branch: `tests/fix-pass`, starting at
`412d9cbbe92d74fa5bfda0915e2c961303643273`. No other branch or worktree
has been fetched, read, checked out or diffed. QA baseline checksums verified
without modifying the baseline. No forge writes; the run log contains only
`local-only run, no forge writes`. PR/issue numbers: none (local only).

The test-author deliverable is one local branch covering the ten supplied
issue-list numbers; these numbers are not forge issue numbers. Focused test
commits and final head will be recorded below. Product files may be changed
temporarily only for the expressly requested mutation experiments and restored
with `git checkout -- FILE`; none will be committed.

| Item | Behavior contract | Initial status |
| --- | --- | --- |
| 1 | Raised tile top projects to identical hover/click coordinate; actual click moves to it | Authored; runtime pending |
| 2 | Same-frame keys; Tab during movement/enemy playback; Space skip does not double-end | Authored; runtime pending |
| 3 | Raised grass move markers change rendered pixels | Authored; GL3 run pending |
| 4 | Open sea and flooded interiors retain blue colour | Authored; GL3 run pending |
| 5 | Blocked shove has visible explanatory feedback; exact core collision events | Authored; runtime pending |
| 6 | Column 3/4 has no long bright stripe, compared with peer boundaries; movement crosses normally | Authored; GL3 run pending |
| 7 | Visible help links ring/halo to acted/spent/done/stunned state | Authored; runtime pending |
| 8 | Real export plus dependency failures, invalid flags, crashed/erroring replay despite matching hash | Failure contracts authored; real export pending |
| 9 | Startup title/story and a usable skip control; skip preserves turn 1 | Authored; runtime pending |
| 10 | Start/settings/quit, pause blocks commands, real fullscreen toggle, fresh-process persistence, corrupt config recovery | Authored; runtime pending |

Expected failures are classified only after a complete strict assertion verdict.
CTest labels them `expected-failing-on-base` and reports code 77 as skipped,
with an explicit XFAIL line. Script errors, timeouts, crashes, empty test runs,
and renderer failures are hard failures. Configure
`-DBREAKWATER_S3_EXPECT_BASE_FAILURES=OFF` to enforce fixed behavior.

Scene tests are registered only when the extension is enabled and Godot is
installed at configure time; core-only sanitizer/GCC jobs remain independent.
The full dev suite requires a built extension and imported Godot resources.

Existing assertions/goldens changed: none. Workflow/build scripts changed:
none. New wiring is confined to `tests/CMakeLists.txt`. No testability seams
have been added to product code.

Mutation gate: Mull 0.35.0, Clang 20.1.x, frontend
`/usr/lib/mull-ir-frontend-20`; per-file baseline and survivor investigation
pending. GDScript mutations will distinguish causal kills from tests that
already fail on base. Missing menu/story implementations have no corresponding
behavior to mutate; that limitation will be recorded rather than fabricating
an implementation.

Core dumps: unlimited, not disabled. Godot test subprocesses run from the
run's `cores/` directory via `BW_S3_CORES`; any generated dumps will be listed
and explained. Generated builds/caches/logs are below WORKTREE or RUN_DIR.

Agent: Codex (via Projects Lead), test author
