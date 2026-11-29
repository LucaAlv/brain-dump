import Foundation
import SwiftData

/// An in-memory store per test. Holds the container so the context outlives `init`.
struct TestStore {
    let container: ModelContainer
    let context: ModelContext

    init() throws {
        container = try InnerFeedStore.container(inMemory: true)
        context = ModelContext(container)
    }
}
