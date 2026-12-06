#!/usr/bin/env bash
# Downloads Godot 4.7-stable (Linux x86_64) into cayocagi/.tools/ and verifies the
# official SHA-512 checksum. Prints the path of the binary on success.
set -euo pipefail
VERSION="4.7-stable"
ZIP="Godot_v${VERSION}_linux.x86_64.zip"
SHA512="b639ca9c1ddea39bb3df89bd5283a51ca6047467abe6b25e9436566f2b2082ede633025073989ecf39c7d5d3c2493d80ea13e3af6dd5e261bbf89e462d6d2214"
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
