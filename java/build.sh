#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ZB="${ZB_JAR:-$HERE/../../ZombieBuddy/libs/ZombieBuddy.jar}"
OUT="$HERE/../42/media/java/client/WTAGarouVisuals.jar"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
mkdir -p "$(dirname "$OUT")"
mapfile -t SOURCES < <(find "$HERE/src" "$HERE/stubs" -name '*.java' | sort)
javac --release 17 -cp "$ZB" -d "$BUILD" "${SOURCES[@]}"
jar --create --file "$OUT" --date=2026-09-21T00:00:00Z -C "$BUILD" wtagarou
# Drop any stale .zbs sidecar so ZombieBuddy loads the rebuilt jar as unsigned
# until tools/sign_jar_zbs.py sign is run against the new hash.
rm -f "$OUT.zbs"
echo "Built $OUT"
