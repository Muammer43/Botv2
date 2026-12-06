#!/usr/bin/env bash
# Downloads Godot 4.3-stable (Linux x86_64) into kat13/.tools/ and verifies the
# official SHA-512 checksum. Prints the path of the binary on success.
set -euo pipefail
VERSION="4.3-stable"
ZIP="Godot_v${VERSION}_linux.x86_64.zip"
SHA512="fd52bb4ba8acc30ca5accd1c566d470ad7282f891ccc0995dfafabcf92bcf76280ce182bf9d80ebd885f3ed2165d01e1fc3f2928436b15498dfbd98656c2a45a"
URL="https://github.com/godotengine/godot-builds/releases/download/${VERSION}/${ZIP}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/.tools/godot"
BIN="$DEST/Godot_v${VERSION}_linux.x86_64"

if [[ -x "$BIN" ]]; then echo "$BIN"; exit 0; fi
mkdir -p "$DEST"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
echo "Downloading $URL" >&2
curl -fL --retry 3 -o "$TMP/$ZIP" "$URL"
echo "$SHA512  $TMP/$ZIP" | sha512sum -c - >&2
unzip -q -o "$TMP/$ZIP" -d "$DEST"
chmod +x "$BIN"
echo "$BIN"
