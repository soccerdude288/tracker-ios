#!/usr/bin/env bash
# Runs the tests.
#
#   scripts/test.sh            package tests (macOS, no simulator)
#   scripts/test.sh golden     check the fixtures against the JavaScript reference (needs Node)
#   scripts/test.sh app        app-hosted tests in the Simulator
#   scripts/test.sh ui         UI tests in the Simulator
#
# Set SIMULATOR to use a different simulator, for example SIMULATOR="iPhone 16".
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FIXTURES="$ROOT/TrackerKit/Tests/TrackerStatsTests/Fixtures"

package_tests() {
  swift test --package-path "$ROOT/TrackerKit"
}

golden_check() {
  local out
  out="$(mktemp -d)"
  TZ=UTC node "$ROOT/tools/golden/gen-stats-vectors.mjs" --out "$out"
  diff -r "$out" "$FIXTURES"
  echo "Fixtures match the JavaScript reference."
}

simulator_tests() {
  xcodebuild test \
    -project "$ROOT/Tracker/Tracker.xcodeproj" \
    -scheme Tracker \
    -destination "platform=iOS Simulator,name=${SIMULATOR:-iPhone 17}" \
    "$@"
}

case "${1:-package}" in
  package) package_tests ;;
  golden)  golden_check ;;
  app)     simulator_tests -skip-testing:TrackerUITests ;;
  ui)      simulator_tests -only-testing:TrackerUITests ;;
  *)       echo "usage: test.sh [package|golden|app|ui]" >&2; exit 2 ;;
esac
