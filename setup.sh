#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$SCRIPT_DIR"
SDK_DIR="${ANDROID_SDK_ROOT:-$PROJECT_DIR/sdk}"
PYTHON_DIR="$SDK_DIR/python"
CMDLINE_URL="https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"
PYTHON_URL="https://github.com/astral-sh/python-build-standalone/releases/download/20261201/cpython-3.11.18%2B20261201-x86_64-unknown-linux-gnu-install_only.tar.gz"
PYTHON_TAR="python.tar.gz"
PYTHON_EXTRACT="tar -xzf"

log() { printf '\n== %s ==\n' "$*"; }
step() { printf '  -> %s\n' "$*"; }
warn() { printf '  !! %s\n' "$*" >&2; }

mkdir -p "$SDK_DIR"
log "SDK dir: $SDK_DIR"

if [ ! -x "$SDK_DIR/cmdline-tools/latest/bin/sdkmanager" ]; then
  step "downloading command-line tools"
  TMP="$(mktemp -d)"
  curl -fsSL --progress-bar "$CMDLINE_URL" -o "$TMP/cmdline-tools.zip"
  rm -rf "$SDK_DIR/cmdline-tools/latest"
  mkdir -p "$SDK_DIR/cmdline-tools"
  unzip -q "$TMP/cmdline-tools.zip" -d "$SDK_DIR/cmdline-tools"
  mv "$SDK_DIR/cmdline-tools/cmdline-tools" "$SDK_DIR/cmdline-tools/latest"
  rm -rf "$TMP"
fi

export ANDROID_SDK_ROOT="$SDK_DIR"
SM="$SDK_DIR/cmdline-tools/latest/bin/sdkmanager"

step "accepting sdk licenses"
yes | "$SM" --sdk_root="$SDK_DIR" --licenses >/dev/null 2>&1 || true

log "installing cmake 4.1.2 + ndk 29.0.14206865 (cmake.dir in build.gradle.kts)"
install_one() {
  local pkg="$1"
  step "installing $pkg"
  if ! "$SM" --sdk_root="$SDK_DIR" --install "$pkg" >/dev/null 2>&1; then
    warn "package not available: $pkg — skipping"
    return 1
  fi
}
install_one "cmake;4.1.2"
install_one "ndk;29.0.14206865"

echo "sdk.dir=$SDK_DIR" > "$PROJECT_DIR/local.properties"
step "wrote sdk.dir=$SDK_DIR"

if [ ! -x "$PYTHON_DIR/bin/python3.11" ]; then
  step "downloading python 3.11"
  TMP="$(mktemp -d)"
  curl -fsSL --progress-bar "$PYTHON_URL" -o "$TMP/$PYTHON_TAR"
  mkdir -p "$PYTHON_DIR"
  $PYTHON_EXTRACT "$TMP/$PYTHON_TAR" -C "$PYTHON_DIR" --strip-components=1
  rm -rf "$TMP"
fi

{
  echo "sdk.dir=$SDK_DIR"
  echo "chaquopy.python=$PYTHON_DIR/bin/python3.11"
} > "$PROJECT_DIR/local.properties"
step "wrote $PROJECT_DIR/local.properties"

log "done"
echo "SDK at $SDK_DIR"
echo "Python 3.11 at $PYTHON_DIR"
