# Inner Feed — v1 spec

Exported from the [Inner Feed v1 spec doc](https://claude.ai/artifact/6wHxpXZawxNqcYxA9cvk4P) on 2026-11-29. Where the build has settled a detail differently, this file is updated to match the code.

## Summary

Inner Feed is a private feed with one reader: you post thoughts, learnings and photos to yourself in seconds, and the ones worth keeping come back weeks later. It sits between the todo app and the journal and replaces neither.

**The problem.** Ideas and self-insights arrive at random moments, like brushing teeth or walking to the metro. The todo app is built for one-line tasks, and mixing reflections into it slows down scheduling. The journal is written from memory in the evening, so many of the day's small insights are gone by then.

**What v1 does.**

- Capture a post (text, photos, or both) in under 5 seconds from anywhere on iPhone.
- Keep every post in a private timeline, synced between iPhone and Mac.
- Resurface past posts in a For You feed weighted toward learnings, quotes and starred ideas.
- Ask for a one-tap reaction to each resurfaced post, so learnings build a history over time.

|  | Todo app (daily-planner) | Inner Feed | Journal |
| --- | --- | --- | --- |
| What goes in | Tasks to schedule | Ideas, learnings, quotes, photos | The day, remembered |
| When | Anytime | Anytime | Evening |
| Typical size | One line | A few lines, maybe a photo | Paragraphs |

## Goals and non-goals

v1 works if, after four weeks of daily use, capturing a thought feels easier than not capturing it, and the feed shows something worth rereading most days.

**Goals**

1. Under 5 seconds from lock screen to saved post.
2. No required decisions at capture: no title, folder or tag.
3. A For You feed that favours what you marked as valuable over raw noise.
4. Learnings that evolve: each one records when you confirmed or revised it.
5. Your data stays yours: private iCloud sync and full Markdown export.

**Non-goals for v1**

- No journal inside the app. Journaling stays separate, so remembering the day stays an unaided exercise.
- No AI features. Auto-tagging and pattern detection come in v2, on-device.
- No sharing, accounts, social features or server.
- No Android, web or Windows.
- No todos. A post that becomes a task goes to daily-planner through the share sheet.

**Design principles**

- **Capture first, organise later.** All structuring happens in the evening sift or the feed, never at capture.
- **Forgetting is a feature.** Unmarked posts fade from the feed over time; most ideas deserve to.
- **Respond, don't just scroll.** Every resurfaced post asks for a one-tap reaction.
- **Quiet by default.** No streaks, badges or guilt notifications. One optional evening reminder.

## Capture

Every entry point opens the same composer with the keyboard already up, or saves without opening the app at all.

| Entry point | What it does | Target |
| --- | --- | --- |
| Lock-screen widget | Opens the composer | Under 5 s to saved |
| Control Center control, Action Button | Opens the composer through an App Intent | Under 5 s |
| Share sheet extension | Saves a photo, link or text selection as a post, with an optional note | Under 5 s |
| Siri and Shortcuts ("Post to Inner Feed") | Saves dictated text without opening the app | Under 10 s |
| Mac global shortcut | Opens a small floating composer | Under 5 s |
| Compose button in the app | Opens the composer from the timeline | No target |

**The composer**

- Cursor in the text field on open; typing and one tap on Save is the whole flow.
- Multi-line text with no length limit, designed for 1 to 10 lines.
- Up to 4 photos from the camera or library. On the Mac, also from Choose Files… or by dropping images on the composer.
- One optional row of type chips: Idea, Learning, Quote. Default is no type.
- An optional star. Dismissing with text present keeps a draft.
- Dictation uses the system keyboard microphone; no custom voice recording in v1.

**Post types**

- **Idea:** a project, plan or brainstorm that might be worth something later.
- **Learning:** something you noticed about yourself, like being happier after office days.
- **Quote:** a line of your own worth keeping word for word.
- **No type:** everything else. Most posts will stay this way, and that is fine.

Each post records its creation time automatically. No location in v1.

## Timeline and evening sift

The timeline is the raw record; the evening sift is the two-minute pass where posts get their type and star.

**Timeline.** The home screen lists posts newest first, grouped by day, like a chat with yourself. Each post shows its text, photo thumbnails, type, star and time.

- Filter by Idea, Learning, Quote or Starred, plus full-text search.
- Tap a post to edit its text, type or star. Edits keep the original creation time.
- Swipe to star, set a type, or delete. Delete offers undo for 5 seconds.
- On the Mac, one window shows the timeline as a list beside the selected post. ⌘N opens the composer, and the Post menu acts on the selected post from the keyboard: Edit Text (⌘E), type (⌘1 Idea, ⌘2 Learning, ⌘3 Quote, ⌘0 No type), Star (⌘D) and Delete (⌘⌫). ⌘Z undoes a delete within those 5 seconds.
- **Unfinished Deletes** lists the posts whose delete is more than a day old and still not carried out, because the device that asked for it never came back. A toolbar button leads there, only while such a post exists; on the Mac, so does Post ▸ Unfinished Deletes…. Each post shows its full text and every photo, with **Restore** and **Delete Now**, which asks first. It is not a trash: a delete that finished is gone.

**Evening sift.** A guided pass over today's posts, meant for after you have written your journal.

1. An optional daily reminder at a time you set (for example 21:30) says "Journal first, then sift."
2. Today's posts appear one at a time as cards.
3. For each card: set a type, star it, or leave it unmarked.
4. The sift ends with a one-line tally, such as "5 posts: 1 learning, 1 starred idea."

The sift never deletes anything. Leaving a post unmarked keeps it in the timeline but lets it fade from the feed. A day of 3 to 8 posts should take under 2 minutes. The app does not hide today's posts before you journal; the reminder's wording is the only nudge.

## For You feed

The feed shows a daily set of 10 past posts, drawn at random but weighted so learnings and quotes come back most often. Posts from today and yesterday never appear: the feed is about the past.

```
Capture ──▶ Evening sift ──▶ Daily draw ──▶ Your reaction
(no decisions)  (type, star,     (10 posts,      (still true, revise,
                 or unmarked)     weighted)        act on it, let go)
                                     ▲                  │
                                     └── updates weight and next date
```

**Daily set.** The set is drawn on the first open after 04:00 and stays the same all day, like an edition rather than an endless scroll. A "More" button draws 5 extra posts. There is no infinite scroll.

**Weights.** Each post's chance of being drawn is its base weight, adjusted by the rules below. Stars only raise ideas and untyped posts; learnings and quotes already rank highest.

| Post | Base weight |
| --- | --- |
| Learning | 10 |
| Quote | 8 |
| Starred idea or starred untyped post | 6 |
| Idea, not starred | 2 |
| Untyped, not starred | 1 |

- **Cooldown.** A post shown in the last 14 days cannot be drawn.
- **Spacing.** Each "Still true" on a learning pushes its next possible showing further out: 14, 30, 60, then 120 days.
- **Fading.** Untyped, unstarred posts older than 90 days drop to 0.1. Rare, but never zero, so old surprises still happen.
- **Anniversaries.** Posts from exactly 1 week, 1 month or 1 year ago get triple weight.
- **Variety.** At most 4 posts of one type per set, and at least 1 post older than 6 months when one exists.

**Reactions.** Each card offers one-tap reactions that fit its type. Skipping a card changes nothing, and every reaction can be undone from the post.

| Type | Reactions | Effect |
| --- | --- | --- |
| Learning | Still true · Revise · Outdated | Still true logs a confirmation and spaces the next showing. Revise opens the editor and keeps the old text in history. Outdated sets weight to 1. |
| Quote | Keep · Retire | Retire sets weight to 0.1. |
| Idea | Act on it · Not now · Let go | Act on it opens the share sheet (for example to daily-planner) and marks it acted on. Let go sets weight to 0.1. |
| Untyped | Idea · Learning · Quote · Let go | Sets the type, or sets weight to 0.1. |

**Belief history.** A learning's detail view lists everything that happened to it: created, each confirmation, each revision with the earlier wording, marked outdated. For example: "Office days make me happier. Created 3 Mar, confirmed 4 times, revised 12 Jun."

## Data model

Three stored entities. Weights and the daily set are computed, never stored.

| Entity | Fields | Purpose |
| --- | --- | --- |
| Post | id, createdAt, updatedAt, text, kind (untyped, idea, learning, quote), isStarred, status (active, outdated, retired, letGo, actedOn), nextEligibleAt, deletionRequestedAt, deletionRequestedBy | One captured thought |
| Attachment | id, post, imageData (external storage), pixelWidth, pixelHeight, order | Up to 4 photos per post |
| PostEvent | id, post, date, kind (created, edited, retyped, starred, shown, reacted), previousText, newValue | History behind belief history and feed weights |

- **The daily draw is a pure function** of posts, events and the date, seeded by the date. iPhone and Mac show the same set without syncing it, and the draw is easy to test.
- **CloudKit rules for SwiftData:** every attribute optional or defaulted, every relationship optional, no unique constraints. Attribute names, and the raw values stored in `kind`, are CloudKit fields: once the schema is in CloudKit's production environment (the first TestFlight build), they can be added to but never renamed or removed.
- **Photos** are downscaled to 2048 px on the long edge before saving, and stored as external data so CloudKit syncs them as assets.
- **Delete** sets `deletionRequestedAt` and `deletionRequestedBy`, a random id for this install of the app that never syncs, and hides the post on every device. Only that install deletes it for real: 5 seconds later, or on its next launch if the app was closed first. Other devices can't tell whether the delete was undone, so they never delete it by themselves: the post stays hidden there until that install's delete, or its undo, arrives. Undo clears both fields. If neither arrives within a day, the person decides in Unfinished Deletes, on any device. Delete Now deletes the post. Restore saves a fresh copy under a new id, with its own events and attachments, and deletes the old record in the same save, so a late delete from the returning device can't reach the copy. Restore is off while part of the post is visibly missing on this device. The post's events and attachments go with it.

## Stack and architecture

A native SwiftUI app for iPhone and Mac with no server: SwiftData stores posts on the device and CloudKit syncs them through your own iCloud.

| Layer | Choice | Why |
| --- | --- | --- |
| UI | SwiftUI, one multiplatform target, iOS 26+ | One codebase; the Mac is mainly for the evening sift and reading |
| Storage | SwiftData in an App Group container | Extensions and widgets write to the same store as the app |
| Sync | CloudKit private database | No backend, free, data stays in your iCloud |
| Capture surfaces | WidgetKit, App Intents, Control Center controls, share extension | The 5-second capture goal depends on them |
| Feed logic | FeedEngine, plain Swift with no UI or storage imports | Pure functions, fully unit-tested |
| Export | Markdown plus JSON, to a folder you pick | You own the archive |

**Project layout** (XcodeGen, same conventions as daily-planner)

- `project.yml`: targets and build settings. `InnerFeed.xcodeproj` is generated from it.
- `InnerFeed/`: the app, iOS and macOS. `Models/` holds the SwiftData models and their operations, `Support/` plain helpers, `Views/` SwiftUI.
- `InnerFeedTests/`: a test bundle with no host app. It compiles `Models/` and `Support/` directly, so tests run on macOS in seconds.
- Later: `InnerFeedWidgets` (M2), `InnerFeedShare` (M2), `FeedEngine` under `InnerFeed/Feed/` (M3).

**Testing.** Test-first throughout. FeedEngine gets exhaustive unit tests: weights, cooldown, spacing schedule, variety caps, and identical draws for the same seed. Model operations are tested against an in-memory container. One UI test covers the capture path end to end.

**Export format.** One Markdown file per day (`posts/2026-11-29.md`), each post a section with time, type, star, text and image links into `attachments/`. A single `inner-feed.json` holds everything, including history, so a later re-import loses nothing.

**Requirement.** CloudKit, and installs that don't expire after 7 days, need a paid Apple Developer membership. Install via Xcode or TestFlight; no App Store release.

## Milestones

Four milestones, each usable on its own. The feed comes third because it needs a few weeks of real posts to be worth judging.

1. **M1: Capture and timeline on iPhone.** Composer, timeline, edit, delete, type and star, local SwiftData store.
   - Done when you have used it as your only capture tool for 7 days, and a post from a cold app launch takes under 5 seconds.
2. **M2: Fast capture and sync.** Lock-screen widget, Control Center control, Action Button and Siri intents, share extension, CloudKit sync, Mac app with timeline.
   - Done when lock screen to saved post takes under 5 seconds, and a post made on iPhone shows on the Mac within a minute.
3. **M3: Evening sift and For You feed.** Sift flow and reminder, FeedEngine, reactions, belief history.
   - Done when FeedEngine's rules are all covered by unit tests, and after 3 weeks of use the daily set feels worth opening most days.
4. **M4: Export and polish.** Markdown and JSON export, search, Mac global shortcut, empty states.
   - Done when a full export opens cleanly in any Markdown editor and the JSON re-imports without loss.

**Deferred to v2**

- Apple Watch app with dictated capture.
- On-device AI: a suggested type during the sift, and recurring themes across learnings.
- Resurfacing by context (weekday, time, place), such as the office learning on Sunday evening.
- An after-journal view comparing today's posts with what you remembered.
- Voice memos with transcription.
- Quotes from other people as their own type.

## Open questions

- [ ] Is "Inner Feed" the name, or a working title?
- [ ] Do you wear an Apple Watch? If so, Watch capture may belong in v1, given how much thinking happens while walking.
- [ ] Should quotes include lines from other people (books, conversations), or only your own?
- [ ] Collect coarse location from day one, so v2 can resurface by place?
- [ ] Where does your journal live? If it is file-based, the export format should match it.
- [ ] Does daily-planner accept shared text or a URL scheme, so "Act on it" can create a todo directly?
