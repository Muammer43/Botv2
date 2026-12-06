#!/usr/bin/env bash
# Resolves the Godot binary: $GODOT, then `godot4`/`godot` on PATH, then .tools/.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -n "${GODOT:-}" ]]; then echo "$GODOT"; exit 0; fi
for c in godot4 godot; do command -v "$c" >/dev/null 2>&1 && { command -v "$c"; exit 0; }; done
if [[ -x "$ROOT"/.tools/godot/Godot_v4.7-stable_linux.x86_64 ]]; then
  echo "$ROOT/.tools/godot/Godot_v4.7-stable_linux.x86_64"; exit 0
fi
"$ROOT/scripts/setup_godot_linux.sh"
