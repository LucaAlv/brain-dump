---
name: verify
description: Build Inner Feed, run it in the iPhone simulator and drive it to check a change at runtime. Use when verifying a change in the running app rather than by tests.
---

# Verify Inner Feed in the simulator

## Build and launch

```sh
xcodegen generate --quiet &&
xcodebuild build -scheme InnerFeed -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -derivedDataPath "$SCRATCH/dd" -quiet CODE_SIGN_IDENTITY=-
```

`CODE_SIGN_IDENTITY=-` signs the build ad hoc, which needs no certificate but still embeds the App Group entitlement. Don't build with `CODE_SIGNING_ALLOWED=NO`: without the entitlement the app can't open its store in the App Group container and crashes at launch.

The app is at `$SCRATCH/dd/Build/Products/Debug-iphonesimulator/InnerFeed.app`. Launch it with the simulator tool's `launch` action. Bundle id: `de.lucaveh.InnerFeed`.

For a clean store, run `xcrun simctl uninstall <UDID> de.lucaveh.InnerFeed` before launching.

## Entering text

The simulator tool's `text` action won't type into the app. Paste instead:

1. Run `printf 'text' | xcrun simctl pbcopy <UDID>`.
2. Paste the text in one of two ways:
   - In an empty field, tap the "Einsetzen von CoreSimulatorBridge" suggestion above the keyboard.
   - In a field that already has text, tap the cursor and choose Paste.

Wait for the composer sheet to finish animating before you tap inside it, or the tap is lost.

## Checking state

Read the store directly instead of trusting the UI:

```sh
G=$(xcrun simctl get_app_container <UDID> de.lucaveh.InnerFeed groups | awk '$1 == "group.de.lucaveh.InnerFeed" {print $2}')
sqlite3 "$G/Library/Application Support/InnerFeed/InnerFeed.store" \
  "select Z_PK, ZTEXT, ZKINDRAW, ZDELETIONREQUESTEDAT from ZPOST; select count(*) from ZPOSTEVENT;"
```

Photo bytes are stored externally in `$G/Library/Application Support/InnerFeed/.InnerFeed_SUPPORT/_EXTERNAL_DATA/`.

To check persistence, run `xcrun simctl terminate` and then `xcrun simctl launch`. Edits in the detail view are committed when the app goes to the background: press HOME first, then terminate.

## Timing-sensitive flows

The undo window is 5 s. One tool call plus a screenshot can take longer than that. To test undo:

1. Swipe to delete.
2. In Bash, run `sleep 1` and then `xcrun simctl io <UDID> screenshot`.
3. Tap Undo.
4. Take another `simctl io` screenshot.

A tap sent straight after the swipe arrives before the undo bar can be hit.

## Flows worth driving

- Compose with a type and a star, post it, and check the timeline row.
- Cancel the composer and reopen it: the draft text should survive, including a relaunch.
- Edit in the detail view. The edit should be saved when you go back and when the app goes to the background.
- Change the type from the detail chips and from the row's context menu.
- Delete by swipe and undo it. Delete from the detail view and kill the app inside the window: the post stays hidden, and the next launch after the window removes it and its events from the store.
- Post photos: the picker allows at most 4, and removing one from the composer should work. Stored files should be JPEG with the long edge at most 2048 px and no `{GPS}` metadata.

## On the Mac

Run `scripts/mac-local-check.sh --open`. It builds a sandboxed copy under bundle id `de.lucaveh.InnerFeed.localcheck`, launches it and prints the `.app` path. The copy keeps its data in `~/Library/Containers/de.lucaveh.InnerFeed.localcheck` and never touches the real App Group or iCloud data. Delete that folder for an empty store. The store is at `Data/Library/Application Support/InnerFeed.store` inside it.

Driving it means taking over the user's screen, so run `/screen-handover` first: it asks for every grant at once and agrees a time window with the user.
