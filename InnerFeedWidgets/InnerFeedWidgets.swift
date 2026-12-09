import AppIntents
import SwiftUI
import WidgetKit

@main
struct InnerFeedWidgets: WidgetBundle {
    var body: some Widget {
        NewPostWidget()
        NewPostControl()
    }
}

/// A static button needs no scheduled refreshes or store data.
private struct NewPostEntry: TimelineEntry {
    let date: Date
}

private struct NewPostProvider: TimelineProvider {
    func placeholder(in context: Context) -> NewPostEntry {
        NewPostEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (NewPostEntry) -> Void) {
        completion(NewPostEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NewPostEntry>) -> Void) {
        completion(Timeline(entries: [NewPostEntry(date: .now)], policy: .never))
    }
}

/// A lock-screen button that opens the composer with the keyboard up. It runs the open-composer
/// intent rather than a URL: the intent opens the app, then reaches `ComposerRouter`, which holds
/// the request until the first window exists, so a cold launch still ends with the composer up.
struct NewPostWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: "de.lucaveh.InnerFeed.NewPost",
            provider: NewPostProvider()
        ) { _ in
            Button(intent: OpenComposerIntent()) {
                Image(systemName: "plus.bubble")
                    .font(.title)
            }
            .buttonStyle(.plain)
            .containerBackground(for: .widget) {
                AccessoryWidgetBackground()
            }
            .accessibilityLabel("New Post")
        }
        .configurationDisplayName("New Post")
        .description("Opens Inner Feed ready to type a new post.")
        .supportedFamilies([.accessoryCircular])
    }
}

/// A button for Control Center, the lock screen's bottom corners and the Action Button that opens
/// the composer with the keyboard up.
struct NewPostControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "de.lucaveh.InnerFeed.NewPostControl") {
            ControlWidgetButton(action: OpenComposerIntent()) {
                Label("New Post", systemImage: "plus.bubble")
            }
        }
        .displayName("New Post")
        .description("Opens Inner Feed ready to type a new post.")
    }
}
