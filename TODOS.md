# Todos

## M2: Fast capture and sync

From the "Milestones" section of `SPEC.md`. M2 is done when going from the lock screen to a saved post takes under 5 seconds, and a post made on the iPhone shows on the Mac within a minute. The entry points and their time targets are in SPEC's "Capture" section.

Order: "Move the store into an App Group" and "App Intents" need nothing first. The widget and control need App Intents. The share extension and CloudKit sync need the App Group store. The Mac app needs App Intents, because both edit the same files. The App Group, widget, share extension and CloudKit todos all edit `project.yml` (targets and entitlements), so expect small merge conflicts there when their branches land.

- [ ] Move the store into an App Group
  - Why: the share extension, and any other extension, must read and write the same store as the app. CloudKit should start syncing from the store's final location, not from one that is about to move.
  - Today `InnerFeedStore.container()` (`InnerFeed/Models/InnerFeedStore.swift`) opens SwiftData's default location inside the app's own container.
  - Done when: the app opens its store in an App Group container on iOS and macOS. On first launch after updating, posts already in the old store, with their photos and history, move to the new one. Nothing is lost if the app is killed partway through the move. In-memory test stores still work.
  - The posts are real data from daily use. The move has to bring along the photo files stored outside the database, and it must not delete the old store until the new one is known to be good.
  - Check the macOS rules for App Group identifiers (a team-ID prefix or `group.`), because one identifier has to work for both the iPhone and Mac apps.
  - Touches: `InnerFeedStore.swift`, `project.yml` (entitlements), new migration code in `Models/` or `Support/` so it can be tested.

- [ ] App Intents: open the composer, and post by Siri
  - Why: the lock-screen widget, the Control Center control and the Action Button all open the composer through this. Siri and Shortcuts save a post without opening the app.
  - Done when:
    - An App Intent and a URL (for example `innerfeed://compose`) both open the app with the composer up and the keyboard showing, from a cold launch or from the background.
    - A "Post to Inner Feed" App Shortcut saves dictated text as a new post through `Post.create` without opening the app, and confirms with a short dialog. It saves nothing for empty text.
    - Both appear in the Shortcuts app.
  - Today the composer is a sheet that `TimelineView` shows from its own `composing` state. The intent needs a way to set that from outside, and the Siri intent needs the app's model container.
  - Keep store changes out of `InnerFeedStore.swift`, which the App Group todo rewrites. Share the container from `InnerFeedApp.swift` or from the intents code instead.
  - Touches: `InnerFeedApp.swift`, `TimelineView.swift`, a new `InnerFeed/Intents/` folder, and any routing state in `Support/` so it can be tested.

- [ ] Lock-screen widget and Control Center control
  - Needs first: App Intents (this reuses its open-composer intent and URL).
  - Done when: a lock-screen widget and a Control Center control each open the composer with the keyboard up. The control can be assigned to the Action Button. On a device, a post from the lock screen is saved in under 5 seconds.
  - SPEC names the target `InnerFeedWidgets`. A control that opens the app needs its intent compiled into both the app and the widget extension.
  - Touches: `project.yml` (new extension target), a new `InnerFeedWidgets/` folder.

- [ ] Share extension
  - Needs first: Move the store into an App Group (this writes into the shared store).
  - Done when: sharing a photo (up to 4), a link or a text selection from another app saves it as a post, with an optional note typed in the share sheet, in under 5 seconds. Photos are downscaled with `PreparedPhoto`, as in the composer. A post shared while the app is running shows in its timeline without a relaunch.
  - SPEC names the target `InnerFeedShare`. How the extension opens the store once CloudKit is on is decided by the CloudKit todo. Until then it calls `InnerFeedStore.container()` as it is.
  - Touches: `project.yml` (new extension target), a new `InnerFeedShare/` folder.

- [ ] CloudKit sync
  - Needs first: Move the store into an App Group (same store configuration and entitlements).
  - Done when: posts, photos and history sync through the CloudKit private database between iPhone and Mac. A post made on one device shows on the other within a minute while both apps are open. Edits, type and star changes, and deletes (including the 5-second undo sweep) behave correctly on both devices. In-memory test stores never touch CloudKit.
  - The models already follow the CloudKit rules (see `CLAUDE.md`). Once the schema is deployed to the production environment (TestFlight), record types and fields can only be added, never renamed or removed, so check the model before the first TestFlight build.
  - Decide whether extensions open the store with CloudKit mirroring or leave syncing to the app, and update the share extension if it already exists.
  - Needs the iCloud container, Push Notifications and the remote-notification background mode on the app. Creating the iCloud container may take a step in the Apple Developer account that only the user can do.
  - Touches: `InnerFeedStore.swift`, `project.yml` (entitlements).

- [ ] Mac app with timeline
  - Needs first: App Intents (both edit `InnerFeedApp.swift` and `TimelineView.swift`). Proving M2's "within a minute" check also needs CloudKit sync, but the Mac work does not.
  - Done when: on the Mac, the app opens to the timeline in a resizable window. ⌘N opens the composer. Posts can be read, edited, retyped, starred and deleted (with undo) using the keyboard and context menus. Attaching photos works from the Mac.
  - Today the app already builds for macOS (`supportedDestinations: [iOS, macOS]` in `project.yml`), but its layout is the iPhone's.
  - Open question: keep the iPhone's single-column timeline, or use a Mac layout such as a sidebar? SPEC says the Mac is mainly for the evening sift (M3) and for reading. The Mac global shortcut is M4.
  - Touches: `InnerFeedApp.swift` (window and commands), `InnerFeed/Views/`.
