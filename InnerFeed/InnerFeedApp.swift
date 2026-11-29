import SwiftData
import SwiftUI

@main
struct InnerFeedApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try InnerFeedStore.container()
        } catch {
            fatalError("Couldn't open the Inner Feed store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            TimelineView()
        }
        .modelContainer(container)
    }
}
