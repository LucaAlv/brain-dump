import AppIntents
import SwiftData
import SwiftUI

@main
struct InnerFeedApp: App {
    let container: ModelContainer

    init() {
        let container: ModelContainer
        do {
            container = try InnerFeedStore.container()
        } catch {
            fatalError("Couldn't open the Inner Feed store: \(error)")
        }
        self.container = container
        // The Siri intent saves through this container, even when the app never shows a window.
        AppDependencyManager.shared.add(dependency: container)
    }

    var body: some Scene {
        WindowGroup {
            TimelineView()
                .environment(ComposerRouter.shared)
                .onOpenURL { ComposerRouter.shared.handle($0) }
        }
        .modelContainer(container)
    }
}
