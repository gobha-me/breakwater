# Independent S3 behavior tests

These tests were authored against `412d9cbbe92d74fa5bfda0915e2c961303643273`
and the read-only QA baseline, without consulting fix branches. They exercise
the real core, scene, input dispatch, framebuffer, and export script.

`raised_move_gl3` keeps the original seed-20 control. The separate
`raised_move_variants_gl3` covers all three engineers over three seeds, retaining
the same colour threshold. An independent triangle-mesh oracle excludes samples
hidden by units or board props. The broader base fixture has a marginal 12/49
pixel shortfall at one tile; see `REPORT.md` for that limitation.

`python3 tests/s3/run.py --case NAME` runs a strict assertion. See `cases.json`
for names. Rendering cases require Xvfb and always select OpenGL3. The runner
isolates Godot user data below `build/s3/`, saves logs and screenshots there,
and treats script errors, crashes, timeouts, and missing assertions as errors.

CTest registers these as `s3.NAME`. Known base defects have the label
`expected-failing-on-base`; their assertion failures return CTest's skip code
77 and print `XFAIL`. Infrastructure failures never become XFAIL. Configure
with `-DBREAKWATER_S3_EXPECT_BASE_FAILURES=OFF` to enforce the fixed behavior.
An unexpectedly passing base case is reported as XPASS, with its assertions
still enforced. No assertions or existing golden images are weakened.
Base classification also requires SHA256 matches against the recorded base
product (`base_product.json`). A changed product receives a strict failing
verdict even with the base-failure option enabled. Export classification checks
the exact export script, which is the unit under test for those fixtures.
The sole accepted engine diagnostic is the exact ConfigFile parse error from
the deliberately malformed `corrupt_settings` fixture. Recovery through the
real settings controls remains mandatory. Other errors and crashes stay hard
failures. A CTest import fixture prepares assets before scene cases run.

`python3 tests/s3/mutate_gd.py --run-dir PATH` temporarily plants one focused
product mutation per available behavior, captures strict test output under
`PATH/mutants/`, then restores each file with `git checkout -- FILE`. It refuses
to touch preexisting product edits. A failure already present on base is
recorded as such, never claimed as a causal mutation kill. Missing menus/story
are recorded as unavailable mutation seams until an implementation exists.

The export tests invoke the real script in a test fixture containing its exact
bytes. External process failures are injected at the dependency boundary; the
export script itself is never mocked. Successful export verification uses the
real build and templates and is separate from those failure fixtures.

`python3 tests/s3/export_artifact.py` runs the real `tools/export.sh --check`,
then independently requires an executable artifact and replays every committed
mission with strict exit/error/outcome/hash checks. It downloads verified Godot
templates into `build/s3/export-real/`; enable its long-running CTest registration
with `-DBREAKWATER_S3_REAL_EXPORT=ON`. Export and mutation runners share a file
lock so a temporary mutation cannot enter a packaged build.

`tests/s3/mull.sh /path/to/run` builds the C++23 tests with Clang 20 and
`mull-ir-frontend-20`, runs all mutators with two workers, and retains reports
under the run's `mutants/mull/`. It preserves Mull's nonzero surviving-mutant
verdict; the repository has no configured minimum score. The full CTest suite
runs separately; Mull excludes `[soak]`, the broad seed witness test, and the
expensive solver determinism test per mutant. Scores include uncovered mutants.
The remaining focused tests exercise every core implementation file.
The wrapper first records the unmutated suite with LLVM instrumentation and
passes the merged profile through `--coverage-info`; Mull's implicit profile
selection undercounted inline/header coverage on this host. Summary tables
show the raw killed/total score and list timeouts separately. The optional
second argument selects a report subdirectory, e.g. `mull-final`.
The focused C++ contracts include exact RNG rejection boundaries, runtime
offered-seed bounds, all seed bytes in replay identity, and (on Linux) a guarded
input page that exposes reads past a replay string_view's end.

For the unchanged local CI gate use `CMAKE_BUILD_PARALLEL_LEVEL=2`,
`CLANG_FORMAT=clang-format-20`, `RUN_CLANG_TIDY="$PWD/tests/s3/tidy.sh"`, and
`GODOT_BIN=/usr/local/bin/godot` with `tools/check.sh`. To run the existing golden
tool on compatibility rendering specifically, set
`GODOT_BIN="$PWD/tests/s3/godot_gl3.sh" tools/golden.sh`. Do not update its golden
to accommodate the existing GL3 rendering defects.
