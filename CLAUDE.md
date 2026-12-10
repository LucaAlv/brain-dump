Inner Feed: a private feed for capturing ideas, learnings about yourself and photos, and resurfacing the good ones later. The product and build plan is in `SPEC.md`; the current milestone is M1 (capture and timeline on iPhone).

## Build and test

Run the tests quietly; a full `xcodebuild` log is hundreds of KB. This builds the app too, prints the reason for each failing test, and exits non-zero on any failure:

```sh
R=$(mktemp -d)/tests.xcresult
xcodegen generate --quiet &&
xcodebuild test -scheme InnerFeed -destination 'platform=macOS,arch=arm64' -quiet -resultBundlePath "$R" CODE_SIGNING_ALLOWED=NO ||
{ xcrun xcresulttool get test-results summary --path "$R"; false; }
```

For the simulator, use `-destination 'platform=iOS Simulator,name=iPhone 18 Pro'`.

CI also builds for the iOS simulator, which compiles the iOS slice of the app that the macOS test build skips: `xcodebuild build -scheme InnerFeed -destination 'generic/platform=iOS Simulator' -quiet CODE_SIGNING_ALLOWED=NO`.

Judge the run by its exit code. A summary with `"result" : "unknown"` and no tests means the build failed; the compile errors are in the output above it.

## Project settings

Change targets, build settings, schemes and Info.plist keys in `project.yml`, then run `xcodegen generate`. It rewrites `InnerFeed.xcodeproj`, which is not committed, so changes made in Xcode's project editor are lost. The target Info.plists (`InnerFeed/Info.plist` and the extension targets') are generated from `project.yml` the same way and not committed either, so edit their keys in `project.yml`, never in the plist.

## Code layout

- `InnerFeed/Models`: SwiftData models and the operations on them (create, edit, retype, star, delete). Operations take `now:` so tests control time, log a `PostEvent`, and save.
- `InnerFeed/Support`: plain helpers with no SwiftUI (image downscaling, timeline grouping, the composer draft).
- `InnerFeed/Views`: SwiftUI only. Views call model operations and hold no rules of their own.
- `InnerFeedTests`: Swift Testing, against an in-memory container. The test bundle compiles `Models` and `Support` directly, so anything tested must live there.

## Model rules

The store syncs through CloudKit's private database (`StoreSync`; simulator builds and builds without the iCloud entitlement stay local), so every model attribute is optional or has a default, every relationship is optional, and nothing uses `@Attribute(.unique)`.

## Agent skills

### Issue tracker

Issues live in this repo's GitHub Issues (LucaAlv/brain-dump), managed with the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
