import SwiftData
import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct InnerFeedApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    #endif
    @State private var container: ModelContainer?

    /// The Mac's one window.
    static let timelineWindow = "timeline"

    init() { StoreSync.startWatching() }

    var body: some Scene {
        #if os(macOS)
        // One window: a private feed needs no second one. Closing it keeps the app running (MacAppDelegate).
        Window("Inner Feed", id: Self.timelineWindow) {
            root
                .frame(minWidth: MacLayout.minWindowSize.width, minHeight: MacLayout.minWindowSize.height)
        }
        .defaultSize(MacLayout.windowSize)
        .windowResizability(.contentMinSize)
        .commands { InnerFeedCommands(storeLoaded: container != nil) }
        #else
        WindowGroup { root }
        #endif
    }

    @ViewBuilder private var root: some View {
        if let container {
            TimelineView()
                .environment(ComposerRouter.shared)
                .modelContainer(container)
        } else {
            // The first launch after updating moves the store, which can take a while with many photos.
            StoreLoadingView()
                .task {
                    do {
                        container = try await InnerFeedStore.loading.value
                    } catch {
                        fatalError("Couldn't open the Inner Feed store: \(error)")
                    }
                }
        }
    }
}

/// Blank while the store opens; on the Mac, says so if it takes longer than a moment.
private struct StoreLoadingView: View {
    @State private var showsProgress = false

    var body: some View {
        ZStack {
            Color.clear
            #if os(macOS)
            if showsProgress { ProgressView("Opening your feed…") }
            #endif
        }
        #if os(macOS)
        .task {
            try? await Task.sleep(for: MacLayout.loadingDelay)
            showsProgress = true
        }
        #endif
    }
}

#if os(macOS)
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    /// ⌘W closes the window, not the app: ⌘N, the Dock icon or Window ▸ Inner Feed brings it back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
#endif
