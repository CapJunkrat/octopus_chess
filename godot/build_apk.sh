#!/usr/bin/env bash
# Builds the signed release APK into ../build/octopus_chess.apk
# Usage: ./build_apk.sh            (release, signed with the octopus_chess release keystore)
#        ./build_apk.sh debug      (debug build, Godot's debug keystore)
# The keystore password is read from the credentials file and passed through
# environment variables, so it never lands in export_presets.cfg or git.
set -euo pipefail
cd "$(dirname "$0")"

GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
CREDS="${OCTO_KEYSTORE_CREDS:-$HOME/Library/Application Support/Godot/keystores/octopus_chess-release-credentials.txt}"
OUT="../build/octopus_chess.apk"
mkdir -p ../build

python3 tools/version.py sync   # VERSION (repo root) is the only place the version is set
GODOT="$GODOT" tests/run_all.sh

if [[ "${1:-release}" == "debug" ]]; then
  OUT="../build/octopus_chess-debug.apk"
  "$GODOT" --headless --export-debug "Android" "$OUT"
else
  [[ -f "$CREDS" ]] || { echo "Missing keystore credentials: $CREDS" >&2; exit 1; }
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(grep '^keystore=' "$CREDS" | cut -d= -f2-)"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$(grep '^alias=' "$CREDS" | cut -d= -f2-)"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(grep '^password=' "$CREDS" | cut -d= -f2-)"
  "$GODOT" --headless --export-release "Android" "$OUT"
fi
ls -lh "$OUT"
