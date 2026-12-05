#!/bin/sh
# Runs the Swift tests, building outside iCloud Drive in ~/Developer/Builds/Zalaga/.build.
cd "$(dirname "$0")" || exit 1
exec swift test --scratch-path "${ZALAGA_BUILD_DIR:-$HOME/Developer/Builds/Zalaga}/.build" "$@"
