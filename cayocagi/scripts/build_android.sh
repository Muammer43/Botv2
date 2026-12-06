#!/usr/bin/env bash
# Builds an Android package with Godot's Gradle export.
#   scripts/build_android.sh apk   -> build/android/cayocagi-debug.apk   (debug-signed, for device testing)
#   scripts/build_android.sh aab   -> build/android/cayocagi-release.aab (release AAB)
# AAB signing: set GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD to your real upload key.
# Without them a throw-away TEST key is generated in secrets/ (git-ignored) — such a bundle is
# NOT uploadable to Google Play as a production artefact; it only proves the pipeline works.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/android_env.sh"
cd "$CAYO_ROOT"
KIND="${1:-apk}"
G="$("$CAYO_ROOT/scripts/_godot.sh")"
TPL="$HOME/.local/share/godot/export_templates/4.7.stable"
[[ -f "$TPL/android_source.zip" ]] || { echo "Run scripts/setup_android_linux.sh first" >&2; exit 2; }

# 1. version from version.properties -> export presets
# shellcheck disable=SC1091
source version.properties
sed -i -E "s/^version\/code=.*/version\/code=${VERSION_CODE}/; s/^version\/name=.*/version\/name=\"${VERSION_NAME}\"/" export_presets.cfg

# 2. Gradle build template (what the editor's "Install Android Build Template" does)
if [[ ! -f android/.build_version || "$(cat android/.build_version)" != "4.7.stable" ]]; then
  rm -rf android; mkdir -p android/build
  unzip -q "$TPL/android_source.zip" -d android/build
  echo -n "4.7.stable" > android/.build_version
  touch android/build/.gdignore
fi

# 3. import + export
"$G" --headless --path . --import >/dev/null 2>&1 || true
mkdir -p build/android
if [[ "$KIND" == "apk" ]]; then
  "$G" --headless --path . --export-debug "Android Debug APK" build/android/cayocagi-debug.apk
  OUT=build/android/cayocagi-debug.apk
else
  if [[ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ]]; then
    mkdir -p secrets
    if [[ ! -f secrets/test-release.keystore ]]; then
      PW="$(head -c 18 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"
      keytool -genkeypair -keystore secrets/test-release.keystore -storepass "$PW" -keypass "$PW" \
        -alias cayocagitest -keyalg RSA -keysize 2048 -validity 10000 \
        -dname "CN=CAYOCAGI TEST ONLY,O=Test,C=TR" >/dev/null 2>&1
      printf 'GODOT_ANDROID_KEYSTORE_RELEASE_USER=cayocagitest\nGODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=%s\n' "$PW" > secrets/test-release.env
    fi
    # shellcheck disable=SC1091
    set -a; source secrets/test-release.env; set +a
    export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$CAYO_ROOT/secrets/test-release.keystore"
    echo "WARNING: signing with a local TEST key (not an upload key)" >&2
  fi
  "$G" --headless --path . --export-release "Android Release AAB" build/android/cayocagi-release.aab
  OUT=build/android/cayocagi-release.aab
fi
ls -la "$OUT"
