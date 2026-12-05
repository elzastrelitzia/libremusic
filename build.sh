#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

if [ ! -f ./gradlew ]; then
  echo "ERROR: ./gradlew not found in $SCRIPT_DIR" >&2
  exit 1
fi

SDK_DIR="${ANDROID_SDK_ROOT:-$SCRIPT_DIR/sdk}"
ADB="$SDK_DIR/platform-tools/adb"

# make compile as default action
ACTION="compile"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --android)    ACTION="android" ;;
    --desktop)    ACTION="desktop" ;;
    --test)       ACTION="compile" ;;
    -h|--help)
      echo "Usage: bash build.sh [--android|--desktop|--test]"
      echo "  --android   build debug APK and install to connected device(s)"
      echo "  --desktop   run the desktop app"
      echo "  --test      compile only android and jvm"
      echo "  (no flag)   compile only"
      exit 0 ;;
    *) echo "ERROR: unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done

log() { printf '\n== %s ==\n' "$*"; }
step() { printf '  -> %s\n' "$*"; }
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

log "SDK dir: ${ANDROID_SDK_ROOT:-$SCRIPT_DIR/sdk}"

case "$ACTION" in
  compile)
    log "compile only android and jvm"
    ./gradlew --no-configuration-cache :app:compileDebugKotlin :desktop:compileKotlin
    echo "compile OK"
    ;;

  android)
    log "android debug build"
    ./gradlew --no-configuration-cache :app:assembleDebug

    command -v "$ADB" >/dev/null 2>&1 || fail "adb not found at $ADB (run setup.sh to install platform-tools)"

    mapfile -t DEVICES < <("$ADB" devices 2>/dev/null | awk 'NR>1 && $2=="device" { print $1 }')

    if [ "${#DEVICES[@]}" -eq 0 ]; then
      fail "no devices connected. APK built but not installed."
    fi

    step "devices: ${DEVICES[*]}"
    APK_DIR="app/build/outputs/apk/debug"

    for serial in "${DEVICES[@]}"; do
      echo ""
      step "[$serial] detecting ABI"
      abi=$("$ADB" -s "$serial" shell getprop ro.product.cpu.abi 2>/dev/null | tr -d '\r' || true)
      echo "    ABI: ${abi:-<none>}"

      apk=""
      if [ -n "$abi" ] && [ -f "$APK_DIR/app-${abi}-debug.apk" ]; then
        apk="$APK_DIR/app-${abi}-debug.apk"
      elif [ -f "$APK_DIR/app-debug.apk" ]; then
        apk="$APK_DIR/app-debug.apk"
      else
        apk=$(ls "$APK_DIR"/*-debug.apk 2>/dev/null | head -1 || true)
      fi

      if [ -z "$apk" ]; then
        echo "    ERROR: no APK for ABI '$abi'. Built: $(ls "$APK_DIR" 2>/dev/null | tr '\n' ' ')" >&2
        continue
      fi

      step "installing $(basename "$apk")"
      if ! "$ADB" -s "$serial" install -r "$apk" >/dev/null 2>&1; then
        echo "    WARN: install failed on $serial" >&2
        continue
      fi
      echo "    OK: installed on $serial"

      if "$ADB" -s "$serial" shell pm path com.elza.pulse.debug >/dev/null 2>&1; then
        "$ADB" -s "$serial" shell monkey -p com.elza.pulse.debug -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
        echo "    OK: launched on $serial"
      else
        echo "    WARN: com.elza.pulse.debug not installed, skipping launch" >&2
      fi
    done

    echo ""
    echo "==> android done."
    ;;

  desktop)
    log "desktop run"
    ./gradlew --no-configuration-cache :desktop:run
    echo "desktop done"
    ;;
esac
