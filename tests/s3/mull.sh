#!/usr/bin/env bash
# Reproduce the core's mutation baseline. Surviving mutants retain Mull's nonzero exit.
set -euo pipefail
cd "$(dirname "$0")/../.."
test_root="$PWD"
evidence="$(realpath -m "${1:-build/s3}")"
export MULL_CONFIG="$test_root/tests/s3/mull.yml"
export LLVM_PROFILE_FILE="$test_root/build/mull/profiles/%p.profraw"
mkdir -p "$evidence/mutants/mull" "$evidence/cores" "$test_root/build/mull/profiles"

cmake -S . -B build/mull -G Ninja \
    -DCMAKE_CXX_COMPILER=clang++-20 -DCMAKE_BUILD_TYPE=Debug \
    -DBREAKWATER_BUILD_EXTENSION=OFF \
    -DCMAKE_CXX_FLAGS='-fpass-plugin=/usr/lib/mull-ir-frontend-20 -fprofile-instr-generate -fcoverage-mapping -grecord-command-line'
cmake --build build/mull --target breakwater_tests -j2

# The unfiltered suite runs separately through CTest. These three exclusions
# avoid expensive random/seed searches per mutant; all five core sources are
# still exercised by the focused behavioral tests, including solver fixtures.
cd "$evidence/cores"
exec mull-runner --workers 2 --timeout 30000 --ld-search-path /lib/x86_64-linux-gnu \
    --include-not-covered --reporters Elements --reporters SQLite \
    --report-dir "$evidence/mutants/mull" "$test_root/build/mull/tests/breakwater_tests" -- \
    '~[soak]' '~every witness*' '~the solver is deterministic' --abort --rng-seed 42
