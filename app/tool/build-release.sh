#!/bin/sh
# Builds the APK people install. Usage: tool/build-release.sh 2 1.1.0
# The first number must go up by one every time.
set -eu
cd "$(dirname "$0")/.."
# Never reuse an old compile in a release.
rm -rf .dart_tool/flutter_build build/app/intermediates/flutter/release
HOST=${HOST:-nudge.fastapps.workers.dev}
flutter build apk --release --target-platform android-arm,android-arm64 \
  --build-number="$1" --build-name="$2" \
  --dart-define=SERVER="wss://$HOST/ws" --dart-define=DOMAIN="$HOST" \
  --dart-define=UPDATE_KEY="$(cat ../signing-keys/nudge-updates.pub)"
