#!/bin/bash
# Builds a Mac copy of Inner Feed that is safe to drive by hand or with computer use, without a
# provisioning profile. It runs sandboxed under its own bundle id, in its own empty container, and never
# touches the real App Group, iCloud data or the installed app.
#
#   scripts/mac-local-check.sh            build it, print the .app path
#   scripts/mac-local-check.sh --open     also quit every running copy and launch the new one
#
# Output goes to $MAC_CHECK_DIR (default: ~/Library/Caches/inner-feed-localcheck, which macOS doesn't
# clear after a few days the way it clears $TMPDIR). The copy's data lives in
# ~/Library/Containers/de.lucaveh.InnerFeed.localcheck; delete that folder for an empty store.
#
# Why it's built this way: the real app's iCloud, push and App Group entitlements need a Mac provisioning
# profile, and ad hoc signing refuses them. So this builds unsigned and signs ad hoc with only the sandbox
# and user-selected-files entitlements. Without the App Group entitlement, macOS still returns a path for
# the group container, and the sandbox then refuses it. So this build sets the MAC_LOCAL_CHECK compile
# condition, which keeps the store in the app's own container (InnerFeedStore.load). No source file is
# changed, and the flag stays in this script's own derived data.
set -euo pipefail

usage() { echo "usage: scripts/mac-local-check.sh [--open]"; }
open_app=false
for arg in "$@"; do
    case $arg in
        --open) open_app=true ;;
        -h | --help) usage; exit 0 ;;
        *) echo "error: unknown argument: $arg" >&2; usage >&2; exit 2 ;;
    esac
done

BUNDLE_ID=de.lucaveh.InnerFeed.localcheck
OUT=${MAC_CHECK_DIR:-$HOME/Library/Caches/inner-feed-localcheck}
ROOT=$(cd "$(dirname "$0")/.." && pwd)

cd "$ROOT"
mkdir -p "$OUT"

xcodegen generate --quiet
set +e
xcodebuild build -scheme InnerFeed -destination 'platform=macOS,arch=arm64' -derivedDataPath "$OUT/dd" -quiet \
    CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG MAC_LOCAL_CHECK' 2>&1 |
    grep -E '(^|: )(fatal error|error|warning): ' | sort -u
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
#
# The nested dylibs are signed first, then the app on its own with a designated requirement naming only
# its bundle id. An ad hoc signature's default requirement is its cdhash, which changes with every build,
# and macOS checks the container against the requirement of the app that made it, so each rebuild would
# look like another app asking for this one's data.
requirement="designated => identifier \"$BUNDLE_ID\""
if ! log=$(codesign --force --deep --sign - "$APP" 2>&1 &&
    codesign --force --sign - --entitlements "$OUT/entitlements.plist" --requirements "=$requirement" "$APP" 2>&1); then
    echo "$log" >&2
    echo "error: couldn't sign $APP" >&2
    exit 1
fi
entitlements=$(codesign -d --entitlements - --xml "$APP" 2>/dev/null || true)
[[ $entitlements == *com.apple.security.app-sandbox* ]] || {
    echo "error: $APP isn't signed with the sandbox entitlement" >&2
    exit 1
}
[[ $(codesign -d -r- "$APP" 2>&1) == *"$requirement"* ]] || {
    echo "warning: $APP kept a per-build requirement; macOS may ask about its container on each rebuild" >&2
}

# The pids of every running copy, wherever it was built: `open` brings an app already running under the same
# bundle id forward instead of launching the one at $APP. Looked up through LaunchServices, which needs no
# Automation access, and by this copy's own bundle id, so the real app is never matched.
running_copies() {
    { lsappinfo find bundleid="$BUNDLE_ID" | grep -oE 'ASN:0x[0-9a-f]+-0x[0-9a-f]+-' || true; } |
        while read -r asn; do lsappinfo info -only pid "$asn"; done |
        sed -nE 's/^"pid"=([0-9]+)$/\1/p'
}

if $open_app; then
    pids=$(running_copies)
    if [ -n "$pids" ]; then
        # shellcheck disable=SC2086 # one pid per word
        kill $pids 2>/dev/null || true
        for _ in $(seq 50); do
            [ -z "$(running_copies)" ] && break
            sleep 0.2
        done
    fi
    if [ -n "$(running_copies)" ]; then
        echo "error: a running copy of $BUNDLE_ID didn't quit within 10 seconds" >&2
        exit 1
    fi
    open "$APP"
fi
echo "$APP"
