#!/usr/bin/env bash
# One-time Linux setup of everything needed to build Android packages:
#   JDK 17, Android SDK (platform 36, build-tools 36.1.0, NDK 29), Godot 4.7 export templates,
#   Godot editor settings (SDK/JDK paths + debug keystore). Needs network access.
# Usage: scripts/setup_android_linux.sh        (uses sudo/apt only if JDK 17 is missing)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/android_env.sh"
GODOT_VERSION="4.7-stable"
TPL_DIR="$HOME/.local/share/godot/export_templates/4.7.stable"
CMDLINE_URL="https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"

[[ -x "$JAVA_HOME/bin/java" ]] || { echo "Installing JDK 17"; (sudo -n true 2>/dev/null && SUDO=sudo || SUDO=); $SUDO apt-get install -y openjdk-17-jdk-headless; }

if [[ ! -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]]; then
  mkdir -p "$ANDROID_HOME/cmdline-tools"; T="$(mktemp -d)"
  curl -fL -o "$T/c.zip" "$CMDLINE_URL"; unzip -q "$T/c.zip" -d "$T"
  mv "$T/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"; rm -rf "$T"
fi
yes | sdkmanager --licenses >/dev/null 2>&1 || true
sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.1.0" "ndk;29.0.14206865" >/dev/null
echo "Android SDK ready in $ANDROID_HOME"

if [[ ! -f "$TPL_DIR/android_source.zip" ]]; then
  T="$(mktemp -d)"; B="https://github.com/godotengine/godot-builds/releases/download/$GODOT_VERSION"
  curl -fL -o "$T/t.tpz" "$B/Godot_v${GODOT_VERSION}_export_templates.tpz"
  curl -fL -o "$T/SUMS" "$B/SHA512-SUMS.txt"
  (cd "$T" && grep " Godot_v${GODOT_VERSION}_export_templates.tpz\$" SUMS | awk '{print $1"  t.tpz"}' | sha512sum -c -)
  mkdir -p "$TPL_DIR"; unzip -q "$T/t.tpz" -d "$T/x"; cp -r "$T"/x/templates/* "$TPL_DIR/"; rm -rf "$T"
fi
echo "Export templates ready in $TPL_DIR"

DEBUG_KS="$HOME/.android/debug.keystore"
if [[ ! -f "$DEBUG_KS" ]]; then
  mkdir -p "$HOME/.android"
  keytool -genkeypair -v -keystore "$DEBUG_KS" -storepass android -keypass android -alias androiddebugkey \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi
mkdir -p "$HOME/.config/godot"
cat > "$HOME/.config/godot/editor_settings-4.7.tres" <<EOT
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/debug_keystore = "$DEBUG_KS"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
EOT
echo "Godot editor settings written. Next: scripts/build_android.sh apk"
