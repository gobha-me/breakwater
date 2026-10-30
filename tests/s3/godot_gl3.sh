#!/usr/bin/env bash
# Feed the repository's unchanged golden/capture tools the required fallback renderer.
set -euo pipefail
exec /usr/local/bin/godot --rendering-driver opengl3 --rendering-method gl_compatibility "$@"
