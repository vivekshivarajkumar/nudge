#!/bin/sh
# Build the native bindings matching pubspec.lock for desktop Flutter tests.
set -eu
cd "$(dirname "$0")/.."
manifest=$(node --input-type=module <<'JS'
import {readFileSync} from 'node:fs';
import {pathToFileURL, fileURLToPath} from 'node:url';
const config = pathToFileURL('.dart_tool/package_config.json');
const plugin = JSON.parse(readFileSync(config)).packages.find(p => p.name === 'flutter_vodozemac');
const root = new URL(plugin.rootUri.replace(/\/?$/, '/'), config);
console.log(fileURLToPath(new URL('rust/Cargo.toml', root)));
JS
)
cargo build --locked --manifest-path "$manifest" --target-dir build/olm-host
