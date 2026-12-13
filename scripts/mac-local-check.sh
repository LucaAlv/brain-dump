#!/bin/bash
# Builds a Mac copy of Inner Feed that is safe to drive by hand or with computer use, without a
# provisioning profile. It runs sandboxed under its own bundle id, in its own empty container, and never
# touches the real App Group, iCloud data or the installed app.
#
#   scripts/mac-local-check.sh            build it, print the .app path
#   scripts/mac-local-check.sh --open     also quit a running copy and launch the new one
#
# Output goes to $MAC_CHECK_DIR (default: $TMPDIR/inner-feed-localcheck). The copy's data lives in
# ~/Library/Containers/de.lucaveh.InnerFeed.localcheck; delete that folder for an empty store.
#
# Why it's built this way: the real app's iCloud, push and App Group entitlements need a Mac provisioning
# profile, and ad hoc signing refuses them. So this builds unsigned and signs ad hoc with only the sandbox
# and user-selected-files entitlements. Without the App Group entitlement, macOS still returns a path for
# the group container, and the sandbox then refuses it. So, for this build only, the store is pointed at
# the app's own container, and the source file is restored when the script exits.
set -euo pipefail

BUNDLE_ID=de.lucaveh.InnerFeed.localcheck
TMP=${TMPDIR:-/tmp}
OUT=${MAC_CHECK_DIR:-${TMP%/}/inner-feed-localcheck}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
STORE_FILE=InnerFeed/Models/InnerFeedStore.swift
GROUP_LINE='let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)'

cd "$ROOT"
mkdir -p "$OUT"

if ! git diff --quiet -- "$STORE_FILE"; then
    echo "error: $STORE_FILE has uncommitted changes; commit or revert them first" >&2
    exit 1
fi
grep -qF "$GROUP_LINE" "$STORE_FILE" || {
    echo "error: $STORE_FILE no longer contains the App Group lookup this script patches" >&2
    exit 1
}

cp "$STORE_FILE" "$OUT/InnerFeedStore.swift.orig"
trap 'cp "$OUT/InnerFeedStore.swift.orig" "$ROOT/$STORE_FILE"' EXIT
sed -i '' "s|$GROUP_LINE|let group: URL? = nil // mac-local-check.sh only, restored on exit|" "$STORE_FILE"

xcodegen generate --quiet
set +e
xcodebuild build -scheme InnerFeed -destination 'platform=macOS,arch=arm64' -derivedDataPath "$OUT/dd" -quiet \
    CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" 2>&1 |
    grep -E 'error|warning: ' | grep -v swift-frontend | sort -u
status=${PIPESTATUS[0]}
set -e
[ "$status" = 0 ] || { echo "error: build failed ($status)" >&2; exit "$status"; }

cp "$OUT/InnerFeedStore.swift.orig" "$STORE_FILE"
git diff --quiet -- "$STORE_FILE" || { echo "error: couldn't restore $STORE_FILE" >&2; exit 1; }

APP="$OUT/dd/Build/Products/Debug/InnerFeed.app"
cat > "$OUT/entitlements.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.files.user-selected.read-only</key><true/>
</dict></plist>
PLIST
codesign --force --deep --sign - --entitlements "$OUT/entitlements.plist" "$APP" 2>&1 | grep -v 'replacing existing' || true

if [ "${1:-}" = --open ]; then
    osascript -e "tell application id \"$BUNDLE_ID\" to quit" 2>/dev/null || true
    while pgrep -qf "$APP/Contents/MacOS"; do sleep 0.2; done
    open "$APP"
fi
echo "$APP"
