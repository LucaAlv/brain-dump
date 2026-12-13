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
# the group container, and the sandbox then refuses it. So this build sets the MAC_LOCAL_CHECK compile
# condition, which keeps the store in the app's own container (InnerFeedStore.load). No source file is
# changed, and the flag stays in this script's own derived data.
set -euo pipefail

BUNDLE_ID=de.lucaveh.InnerFeed.localcheck
TMP=${TMPDIR:-/tmp}
OUT=${MAC_CHECK_DIR:-${TMP%/}/inner-feed-localcheck}
ROOT=$(cd "$(dirname "$0")/.." && pwd)

cd "$ROOT"
mkdir -p "$OUT"

xcodegen generate --quiet
set +e
xcodebuild build -scheme InnerFeed -destination 'platform=macOS,arch=arm64' -derivedDataPath "$OUT/dd" -quiet \
    CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG MAC_LOCAL_CHECK' 2>&1 |
    grep -E 'error|warning: ' | grep -v swift-frontend | sort -u
status=${PIPESTATUS[0]}
set -e
[ "$status" = 0 ] || { echo "error: build failed ($status)" >&2; exit "$status"; }

APP="$OUT/dd/Build/Products/Debug/InnerFeed.app"
cat > "$OUT/entitlements.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.files.user-selected.read-only</key><true/>
</dict></plist>
PLIST

# A copy without the sandbox would keep its store in the user's own ~/Library/Application Support, so
# anything short of a sandboxed signature stops here.
if ! log=$(codesign --force --deep --sign - --entitlements "$OUT/entitlements.plist" "$APP" 2>&1); then
    echo "$log" >&2
    echo "error: couldn't sign $APP" >&2
    exit 1
fi
entitlements=$(codesign -d --entitlements - --xml "$APP" 2>/dev/null || true)
[[ $entitlements == *com.apple.security.app-sandbox* ]] || {
    echo "error: $APP isn't signed with the sandbox entitlement" >&2
    exit 1
}

if [ "${1:-}" = --open ]; then
    # By path, so only the copy at $APP is quit, and without Automation access, which may be refused.
    running="$APP/Contents/MacOS/"
    pkill -f "$running" || true
    for _ in $(seq 50); do
        pgrep -qf "$running" || break
        sleep 0.2
    done
    if pgrep -qf "$running"; then
        echo "error: the running copy at $APP didn't quit within 10 seconds" >&2
        exit 1
    fi
    open "$APP"
fi
echo "$APP"
