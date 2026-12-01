#!/usr/bin/env bash
# Builds the signed APKs into ../build/.
#   ./build_apk.sh               plain APK      ../build/octopus_chess.apk          (com.johnz.octopuschess)
#   ./build_apk.sh taptap        TapTap APK     ../build/octopus_chess-taptap.apk   (com.johnz.octopuschess; same package and key as the plain APK)
#   ./build_apk.sh all           both
#   add "debug" for debug builds (Godot's debug keystore), e.g. ./build_apk.sh taptap debug
#
# plain  : the offline game. No TapTap code, no internet permission (checked below).
# taptap : adds TapTap login + 实名认证/防沉迷 (addons/taptap_gate + ../android_plugin), via a
#          Gradle build. Needs the TapTap Client ID / Client Token in octopus_chess-taptap.txt at
#          the repo root (git-ignored) or in ~/Library/Application Support/Godot/keystores/
#            client_id=...
#            client_token=...
#          (developer console: 游戏服务 > 应用配置; any server_secret line is ignored and never
#          goes into the APK). Without it the APK is still built, named
#          *-unconfigured.apk, and the game shows a configuration error instead of the login.
# Passwords and TapTap keys are read from files outside the repo and passed through
# environment variables, so they never land in export_presets.cfg or git.
set -euo pipefail
cd "$(dirname "$0")"

GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
KEYS_DIR="$HOME/Library/Application Support/Godot/keystores"
CREDS="${OCTO_KEYSTORE_CREDS:-$KEYS_DIR/octopus_chess-release-credentials.txt}"
# TapTap keys: the repo root (git-ignored) first, then next to the keystore
TAPTAP_CREDS="${OCTO_TAPTAP_CREDS:-}"
if [[ -z "$TAPTAP_CREDS" ]]; then
  TAPTAP_CREDS="../octopus_chess-taptap.txt"
  [[ -f "$TAPTAP_CREDS" ]] || TAPTAP_CREDS="$KEYS_DIR/octopus_chess-taptap.txt"
fi
export JAVA_HOME="${JAVA_HOME:-/Users/johnzy/dev-tools/jdk/jdk-17.0.21+9/Contents/Home}"
ANDROID_SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
AAPT2="$(ls -d "$ANDROID_SDK"/build-tools/*/ | sort -V | tail -1)aapt2"

FLAVOR=plain
MODE=release
for arg in "$@"; do
  case "$arg" in
    plain|taptap|all) FLAVOR="$arg" ;;
    release|debug) MODE="$arg" ;;
    *) echo "unknown argument: $arg (use plain|taptap|all and release|debug)" >&2; exit 2 ;;
  esac
done
mkdir -p ../build

python3 tools/version.py sync   # VERSION (repo root) is the only place the version is set
IFS=. read -r V_MAJOR V_MINOR V_PATCH < ../VERSION
VERSION_CODE=$((V_MAJOR * 10000 + V_MINOR * 100 + V_PATCH))
GODOT="$GODOT" tests/run_tests.sh   # quick set; `tests/run_tests.sh all` adds the slow ai / chains tests

if [[ "$MODE" == release ]]; then
  [[ -f "$CREDS" ]] || { echo "Missing keystore credentials: $CREDS" >&2; exit 1; }
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(grep '^keystore=' "$CREDS" | cut -d= -f2-)"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$(grep '^alias=' "$CREDS" | cut -d= -f2-)"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(grep '^password=' "$CREDS" | cut -d= -f2-)"
fi

suffix() { [[ "$MODE" == debug ]] && echo "-debug" || echo ""; }

export_preset() {  # <preset name> <output apk> [extra godot args...]
  local preset="$1" out="$2"; shift 2
  "$GODOT" --headless "$@" "--export-$MODE" "$preset" "$out"
  [[ -f "$out" ]] || { echo "export of '$preset' produced no APK" >&2; exit 1; }
  rm -f "$out.idsig"   # v4 signature for adb incremental installs; not shipped, keep ../build to the APKs
}

# Capture aapt2 output before grepping: `aapt2 ... | grep -q` lets grep exit early, aapt2 then
# dies of SIGPIPE and pipefail turns a match into a failure.
manifest() { "$AAPT2" dump xmltree --file AndroidManifest.xml "$1" 2>/dev/null; }
permissions() { "$AAPT2" dump permissions "$1" 2>/dev/null; }
package_name() { "$AAPT2" dump badging "$1" 2>/dev/null | sed -n "s/^package: name='\([^']*\)'.*/\1/p"; }
# 64-bit only: every native library must be arm64-v8a (32-bit doubled the size for few phones)
check_abi() {
  local other; other="$(unzip -Z1 "$1" 'lib/*' 2>/dev/null | grep -v '^lib/arm64-v8a/' || true)"
  [[ -z "$other" ]] || { echo "APK has non-arm64 native libraries:" >&2; echo "$other" >&2; rm -f "$1"; exit 1; }
}

# ../build holds only the current pair of APKs. Before building over one from another version,
# move it to ../releases/ as octopus_chess-<flavor>-<versionName>-v<versionCode>.apk.
archive_old() {  # <apk> <flavor>
  local apk="$1" flavor="$2" info name code
  [[ -f "$apk" ]] || return 0
  info="$("$AAPT2" dump badging "$apk" 2>/dev/null || true)"   # no `| head`: see manifest() above
  code="$(sed -n "s/.*versionCode='\([0-9]*\)'.*/\1/p" <<<"$info")"
  name="$(sed -n "s/.*versionName='\([^']*\)'.*/\1/p" <<<"$info")"
  if [[ "$code" == "$VERSION_CODE" ]]; then
    rm -f "$apk"; return 0   # same version: just rebuilt
  fi
  mkdir -p ../releases
  mv -f "$apk" "../releases/octopus_chess-$flavor-${name:-unknown}-v${code:-0}.apk"
  echo "archived the $name $flavor APK to ../releases/"
}

build_plain() {
  local out="../build/octopus_chess$(suffix).apk"
  archive_old "$out" offline
  export_preset "Android" "$out"
  # the plain build must stay offline and free of TapTap code
  local perms man
  perms="$(permissions "$out")"; man="$(manifest "$out")"
  if grep -q "android.permission.INTERNET" <<<"$perms"; then
    echo "plain APK requests the internet permission; refusing it" >&2; rm -f "$out"; exit 1
  fi
  if grep -q -i "taptap" <<<"$man"; then
    echo "plain APK contains TapTap entries; refusing it" >&2; rm -f "$out"; exit 1
  fi
  check_abi "$out"
  [[ "$(package_name "$out")" == com.johnz.octopuschess ]] || { echo "plain APK has the wrong package name" >&2; exit 1; }
  echo "plain APK ok: com.johnz.octopuschess, offline"
  ls -lh "$out"
}

build_taptap() {
  local out="../build/octopus_chess-taptap$(suffix).apk"
  archive_old "$out" taptap
  unset OCTOPUS_TAPTAP_EXPORT_CLIENT_ID OCTOPUS_TAPTAP_EXPORT_CLIENT_TOKEN
  if [[ -f "$TAPTAP_CREDS" ]]; then
    export OCTOPUS_TAPTAP_EXPORT_CLIENT_ID="$(grep '^client_id=' "$TAPTAP_CREDS" | cut -d= -f2- | tr -d '[:space:]')"
    export OCTOPUS_TAPTAP_EXPORT_CLIENT_TOKEN="$(grep '^client_token=' "$TAPTAP_CREDS" | cut -d= -f2- | tr -d '[:space:]')"
  fi
  if [[ -z "${OCTOPUS_TAPTAP_EXPORT_CLIENT_ID:-}" || -z "${OCTOPUS_TAPTAP_EXPORT_CLIENT_TOKEN:-}" ]]; then
    out="../build/octopus_chess-taptap$(suffix)-unconfigured.apk"
    echo "WARNING: no TapTap Client ID / Client Token ($TAPTAP_CREDS); building $out" >&2
  fi
  # the plugin AAR (copied into addons/taptap_gate/bin by the Gradle build)
  (cd ../android_plugin && echo "sdk.dir=$ANDROID_SDK" > local.properties && ./gradlew assemble -q --console=plain)
  # Godot's Gradle build template (godot/android/, not in git) for this Godot version
  local extra=()
  local want; want="$("$GODOT" --version | sed -E 's/^([0-9]+\.[0-9]+(\.[0-9]+)?\.[a-z]+).*/\1/')"
  if [[ ! -d android/build ]] || ! grep -q "$want" android/.build_version 2>/dev/null; then
    rm -rf android
    extra=(--install-android-build-template)
  fi
  export_preset "Android TapTap" "$out" ${extra[@]+"${extra[@]}"}
  check_abi "$out"
  [[ "$(package_name "$out")" == com.johnz.octopuschess ]] || { echo "TapTap APK has the wrong package name" >&2; exit 1; }
  grep -q "org.godotengine.plugin.v2.TapTapGate" <<<"$(manifest "$out")" || { echo "TapTap APK is missing the TapTapGate plugin" >&2; exit 1; }
  # the server secret is for servers only: it must never ship inside the APK
  local secret=""
  [[ -f "$TAPTAP_CREDS" ]] && secret="$(grep '^server_secret=' "$TAPTAP_CREDS" | cut -d= -f2- | tr -d '[:space:]')"
  if [[ -n "$secret" ]] && unzip -p "$out" | LC_ALL=C grep -a -q -F "$secret"; then
    echo "TapTap APK contains the server secret; refusing it" >&2; rm -f "$out"; exit 1
  fi
  echo "TapTap APK ok: com.johnz.octopuschess, TapTapGate plugin + TapSDK"
  permissions "$out" | grep "uses-permission" | sed 's/^/  /'
  ls -lh "$out"
}

case "$FLAVOR" in
  plain) build_plain ;;
  taptap) build_taptap ;;
  all) build_plain; build_taptap ;;
esac
