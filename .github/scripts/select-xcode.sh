#!/bin/bash
# Chooses the Xcode that builds and tests the native app, for the rest of the job: the `xcode-27` runner has several and its default is an older one.
# It is taken by its version and never falls back to another: 27.3 is the first SDK with Live Activities for the Mac, and a release built with another Xcode is another app.
# A new version is changed here and nowhere else.
set -euo pipefail
VERSION=27.3
APP="/Applications/Xcode_$VERSION.app"
fail() {
  echo "::error title=Xcode $VERSION is not on this runner::$1"
  echo "The runner has:"
  ls -d /Applications/Xcode*.app 2> /dev/null || echo "no Xcode"
  exit 1
}
[ -d "$APP/Contents/Developer" ] || fail "there is no $APP (see the xcode-27 image in actions/runner-images, and .github/scripts/select-xcode.sh)"
export DEVELOPER_DIR="$APP/Contents/Developer"
FOUND="$(xcodebuild -version)" || fail "the xcodebuild of $APP does not run"
echo "$FOUND"
[ "$(head -n 1 <<< "$FOUND")" = "Xcode $VERSION" ] || fail "$APP is another version"
echo "macOS SDK $(xcrun --sdk macosx --show-sdk-version)"
swift --version
echo "DEVELOPER_DIR=$DEVELOPER_DIR" >> "$GITHUB_ENV"
