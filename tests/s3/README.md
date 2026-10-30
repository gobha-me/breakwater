# Independent S3 behavior tests

These tests were authored against `412d9cbbe92d74fa5bfda0915e2c961303643273`
and the read-only QA baseline, without consulting fix branches. They exercise
the real core, scene, input dispatch, framebuffer, and export script.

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
