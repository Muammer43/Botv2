#!/usr/bin/env bash
# Imports the project and runs the whole automated suite headless.
# Usage: scripts/run_tests.sh [--filter=test_player]
# Exit code 0 only if the runner reports 0 failures.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
G="$("$ROOT/scripts/_godot.sh")"
cd "$ROOT"
echo "Godot: $G ($("$G" --version))"
"$G" --headless --path . --import >/dev/null 2>&1 || true
# The headless "dummy" renderer prints harmless noise; it is filtered here.
NOISE='^ALSA|mesh_get_surface_count|Parameter "m" is null|audio_driver|ERR_CANT_OPEN'
OUT="$(mktemp)"
"$G" --headless --path . res://tests/test_runner.tscn -- "$@" 2>&1 | grep -v -E "$NOISE" | tee "$OUT"
# A GDScript runtime error aborts a test method silently (it would still count as passed), so it fails the run.
if grep -q "SCRIPT ERROR" "$OUT"; then echo "FAIL: script errors above"; exit 1; fi
if grep -q -E "^=== [0-9]+ passed, 0 failed" "$OUT"; then exit 0; else exit 1; fi
