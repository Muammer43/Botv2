#!/usr/bin/env bash
# Starts the game (needs a display + Vulkan). Usage: scripts/run_game.sh
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
G="$("$ROOT/scripts/_godot.sh")"
cd "$ROOT"
"$G" --path . --import >/dev/null 2>&1 || true
exec "$G" --path . "$@"
