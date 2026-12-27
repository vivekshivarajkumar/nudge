#!/bin/sh
# Builds "Nudge Test", which installs beside Nudge and has a server of its own
# (server/wrangler.trial.jsonc). Usage: HOST=nudge-trial.example.workers.dev tool/build-test.sh 1
set -eu
cd "$(dirname "$0")/.."
rm -rf .dart_tool/flutter_build build/app/intermediates/flutter/release
flutter build apk --release --target-platform android-arm,android-arm64 \
  --build-number="$1" --build-name="$1" --dart-define=TEST_APP=1 \
  --dart-define=SERVER="wss://$HOST/ws" --dart-define=DOMAIN="$HOST"
