#!/usr/bin/env bash
# Source this file:  source scripts/android_env.sh
# Defaults match scripts/setup_android_linux.sh; override by exporting the variables first.
[[ -x /usr/lib/jvm/java-17-openjdk-amd64/bin/java ]] && export JAVA_HOME="${CAYO_JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-amd64}"
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-amd64}"
export ANDROID_HOME="${ANDROID_HOME:-/opt/android-sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
CAYO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export CAYO_ROOT
