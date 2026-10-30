#!/usr/bin/env bash
# Reproduce the core's mutation baseline. Surviving mutants retain Mull's nonzero exit.
set -euo pipefail
cd "$(dirname "$0")/../.."
test_root="$PWD"
evidence="$(realpath -m "${1:-build/s3}")"
report_label="${2:-mull}"
export MULL_CONFIG="$test_root/tests/s3/mull.yml"
export LLVM_PROFILE_FILE="$test_root/build/mull/profiles/%p.profraw"
mkdir -p "$evidence/mutants/$report_label" "$evidence/cores" "$test_root/build/mull/profiles"

cmake -S . -B build/mull -G Ninja \
    -DCMAKE_CXX_COMPILER=clang++-20 -DCMAKE_BUILD_TYPE=Debug \
    -DBREAKWATER_BUILD_EXTENSION=OFF \
    -DCMAKE_CXX_FLAGS='-fpass-plugin=/usr/lib/mull-ir-frontend-20 -fprofile-instr-generate -fcoverage-mapping -grecord-command-line'
cmake --build build/mull --target breakwater_tests -j2

# The unfiltered suite runs separately through CTest. These three exclusions
# avoid expensive random/seed searches per mutant; all five core sources are
# still exercised by the focused behavioral tests, including solver fixtures.
cd "$evidence/cores"
LLVM_PROFILE_FILE="$evidence/mutants/$report_label/base.profraw" \
    "$test_root/build/mull/tests/breakwater_tests" \
    '~[soak]' '~every witness*' '~the solver is deterministic' --abort --rng-seed 42 \
    > "$evidence/mutants/$report_label/base-test.log" 2>&1
llvm-profdata-20 merge -sparse "$evidence/mutants/$report_label/base.profraw" \
    -o "$evidence/mutants/$report_label/base.profdata"
exec mull-runner --workers 2 --timeout 30000 --ld-search-path /lib/x86_64-linux-gnu \
    --coverage-info "$evidence/mutants/$report_label/base.profdata" \
    --include-not-covered --reporters Elements --reporters SQLite \
    --report-dir "$evidence/mutants/$report_label" "$test_root/build/mull/tests/breakwater_tests" -- \
    '~[soak]' '~every witness*' '~the solver is deterministic' --abort --rng-seed 42
