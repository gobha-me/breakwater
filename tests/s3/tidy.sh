#!/usr/bin/env bash
# Keep the repository's unchanged clang-tidy gate within the host's two-worker limit.
set -euo pipefail
exec run-clang-tidy-20 -j 2 "$@"
