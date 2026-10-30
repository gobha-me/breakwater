#!/usr/bin/env bash
# Standalone Linux build using verified official Godot 4.7.2 templates.
#   tools/export.sh             build into build/export/
#   tools/export.sh --check     also replay all missions and campaigns
#   tools/export.sh --itch      check, then package a local itch.io upload ZIP
# No upload or account access is performed.
set -euo pipefail
cd "$(dirname "$0")/.."

check=false
package=false
for arg in "$@"; do
    case "$arg" in
        --check) check=true ;;
        --itch) check=true; package=true ;;
        *) echo "usage: tools/export.sh [--check] [--itch]" >&2; exit 2 ;;
    esac
done

mkdir -p build/export
archive="$PWD/build/export/breakwater-linux-x86_64.zip"
# A failed packaging attempt must not leave an older upload candidate behind.
if $package; then rm -f "$archive" "$archive.sha256"; fi

version="4.7.2"
godot="${GODOT_BIN:-godot}"
engine_version="$("$godot" --version)"
[[ "$engine_version" == "$version.stable."* ]] || {
    echo "export: Godot $version required; found $engine_version" >&2; exit 2;
}
base="https://github.com/godotengine/godot/releases/download/${version}-stable"
cache="${BREAKWATER_CACHE:-$HOME/.cache/breakwater}"
templates="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/${version}.stable"
tpz="Godot_v${version}-stable_export_templates.tpz"

if [[ ! -f "$templates/linux_release.x86_64" || ! -f "$templates/version.txt" ]]; then
    mkdir -p "$cache"
    [[ -f "$cache/SHA512-SUMS.txt" ]] || curl -sSfL -o "$cache/SHA512-SUMS.txt" "$base/SHA512-SUMS.txt"
    [[ -f "$cache/$tpz" ]] || curl -sSfL -o "$cache/$tpz" "$base/$tpz"
    (cd "$cache" && grep " $tpz\$" SHA512-SUMS.txt | sha512sum -c --quiet -)
    mkdir -p "$templates"
    unzip -q -o -j "$cache/$tpz" 'templates/linux_release.x86_64' 'templates/version.txt' -d "$templates"
fi
[[ "$(cat "$templates/version.txt")" == "$version.stable" ]] || {
    echo "export: export template version does not match Godot $version" >&2; exit 2;
}

# The exporting editor loads the debug extension; the standalone game loads
# the release extension. A clean checkout must provide both.
cmake --preset dev >/dev/null
cmake --build --preset dev --target breakwater_extension >/dev/null
cmake --preset release >/dev/null
cmake --build --preset release --target breakwater_extension >/dev/null
mkdir -p game/.godot
stage="$(mktemp -d "$PWD/build/export-stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
grep -qxF "res://bin/breakwater.gdextension" game/.godot/extension_list.cfg 2>/dev/null ||
    echo "res://bin/breakwater.gdextension" >> game/.godot/extension_list.cfg
# Use the same first-import workaround as the smoke gate.
"$godot" --headless --path game --import >build/export/import.log 2>&1 ||
    "$godot" --headless --path game --import >build/export/import.log 2>&1
"$godot" --headless --path game --export-release "Linux" "$stage/breakwater.x86_64" \
    >build/export/export.log 2>&1 || { tail -20 build/export/export.log; exit 1; }
problems='SCRIPT ERROR|^ERROR|leaked at exit|Leaked instance'
if grep -qE "$problems" build/export/import.log build/export/export.log; then
    echo "export: engine errors during import/export" >&2
    grep -E "$problems" build/export/import.log build/export/export.log >&2
    exit 1
fi

if $check; then
    status=0
    for log in tests/logs/*.log tests/logs/campaigns/*.log; do
        [[ -f "$log" ]] || continue
        hashes="${log%.log}.hashes"
        if [[ "$log" == tests/logs/campaigns/* ]]; then
            score="$(grep '^campaign score ' "$hashes" | cut -d' ' -f3)"
            ending="$(grep -E '^campaign (finished|unfinished)$' "$hashes" | cut -d' ' -f2)"
            campaign="$(grep -E '^campaign [0-9]+$' "$log" | cut -d' ' -f2)"
            missions="$(grep -c '^mission ' "$log")"
            expected="^autoplay: campaign $campaign, $missions missions, score $score, $ending$"
        else
            hash="$(grep '^end ' "$hashes" | tail -1 | cut -d' ' -f3)"
            outcome="$(grep '^outcome ' "$hashes" | cut -d' ' -f2)"
            expected="^autoplay: [0-9]+ commands, outcome $outcome, hash $hash$"
        fi
        exit_status=0
        out="$(timeout 300 "$stage/breakwater.x86_64" --headless -- --autoplay="$PWD/$log" 2>&1)" || exit_status=$?
        if [[ $exit_status -eq 0 ]] && ! grep -qE "$problems" <<<"$out" && grep -qE "$expected" <<<"$out"; then
            echo "  ok   exported build autoplays $log"
        else
            echo "  FAIL exported build $log (exit $exit_status): expected $expected"
            tail -10 <<<"$out"
            status=1
        fi
    done
    [[ $status -eq 0 ]] || exit "$status"
fi

for required in breakwater.x86_64 libbreakwater.linux.template_release.x86_64.so; do
    [[ -s "$stage/$required" ]] || { echo "export: missing $required" >&2; exit 1; }
done
[[ -x "$stage/breakwater.x86_64" ]] || { echo "export: game is not executable" >&2; exit 1; }
cp tools/export/README-linux.txt "$stage/README.txt"
cp LICENSE "$stage/LICENSE.txt"
cp assets/PROVENANCE.md "$stage/ASSET-PROVENANCE.md"
if $package; then
    # Explicit files avoid stale artifacts, logs, test resources and debug
    # libraries; zip preserves the executable permission of the Linux game.
    (cd "$stage" && zip -q breakwater-linux-x86_64.zip breakwater.x86_64 \
        libbreakwater.linux.template_release.x86_64.so README.txt LICENSE.txt ASSET-PROVENANCE.md)
    (cd "$stage" && sha256sum breakwater-linux-x86_64.zip >breakwater-linux-x86_64.zip.sha256)
    mv "$stage/breakwater-linux-x86_64.zip" "$archive"
    mv "$stage/breakwater-linux-x86_64.zip.sha256" "$archive.sha256"
    echo "export: local upload candidate $archive (not uploaded)"
fi
cp -a "$stage/." build/export/
echo "export: Linux x86_64 release ready in build/export/"
