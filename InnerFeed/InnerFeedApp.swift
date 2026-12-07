import SwiftData
import SwiftUI

@main
struct InnerFeedApp: App {
    /// Started once at launch and shared by every window, so two windows can't run the store move twice.
    private let loading = Task { try await InnerFeedStore.load() }
    @State private var container: ModelContainer?

    var body: some Scene {
        WindowGroup {
            if let container {
                TimelineView()
                    .modelContainer(container)
            } else {
                // The first launch after updating moves the store, which can take a while with many photos.
                Color.clear
                    .task {
                        do {
                            container = try await loading.value
                        } catch {
                            fatalError("Couldn't open the Inner Feed store: \(error)")
                        }
                    }
            }
        }
    }
}
