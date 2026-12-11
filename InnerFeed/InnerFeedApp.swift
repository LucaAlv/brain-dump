import SwiftData
import SwiftUI

@main
struct InnerFeedApp: App {
    @State private var container: ModelContainer?

    init() { StoreSync.startWatching() }

    var body: some Scene {
        WindowGroup {
            if let container {
                TimelineView()
                    .environment(ComposerRouter.shared)
                    .modelContainer(container)
            } else {
                // The first launch after updating moves the store, which can take a while with many photos.
                Color.clear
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
}
