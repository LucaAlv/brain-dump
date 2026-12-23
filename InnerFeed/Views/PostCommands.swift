import SwiftUI

/// What the Post menu acts on: the front window's selected post, and whether its commands are on. The
/// timeline publishes one with `focusedSceneValue`.
struct PostCommands {
    var id: UUID?
    var kind: PostKind
    var isStarred: Bool
    /// The window's composer sheet is up.
    var isComposing: Bool
    /// A text field in the window has focus.
    var isEditingText: Bool
    /// The window's Unfinished Deletes sheet is up.
    var isShowingUnfinishedDeletes: Bool
    /// A post is waiting in Unfinished Deletes.
    var hasUnfinishedDeletes: Bool
    var edit: () -> Void
    var setKind: (PostKind) -> Void
    var toggleStar: () -> Void
    var delete: () -> Void
    var openUnfinishedDeletes: () -> Void

    var state: PostMenuState {
        PostMenuState(
            hasSelection: id != nil, isComposing: isComposing, isEditingText: isEditingText,
            isShowingUnfinishedDeletes: isShowingUnfinishedDeletes, hasUnfinishedDeletes: hasUnfinishedDeletes
        )
    }
}

extension FocusedValues {
    @Entry var postCommands: PostCommands?
}

#if os(macOS)
/// The Mac's menu commands: File ▸ New Post, the Post menu and Window ▸ Inner Feed.
struct InnerFeedCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @FocusedValue(\.postCommands) private var post
    let storeLoaded: Bool

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Post") {
                // Brings the one window forward, or reopens it; the router opens the composer in it.
                openWindow(id: InnerFeedApp.timelineWindow)
                ComposerRouter.shared.openComposer()
            }
            .keyboardShortcut("n")
            .disabled(!storeLoaded)
        }
        CommandGroup(before: .windowList) {
            // SwiftUI lists no item for the one Window scene, so after ⌘W the menus had no way back to it.
            Button("Inner Feed") { openWindow(id: InnerFeedApp.timelineWindow) }
            Divider()
        }
        CommandMenu("Post") {
            let state = post?.state ?? PostMenuState(hasSelection: false, isComposing: false, isEditingText: false)
            Button("Edit Text") { post?.edit() }
                .keyboardShortcut("e")
                .disabled(!state.canAct)
            // A section, not a Type submenu: SwiftUI builds a submenu's items only once it is first opened,
            // so ⌘1–⌘3 and ⌘0 did nothing until then.
            Section("Type") {
                ForEach(Self.typeKeys, id: \.kind) { option in
                    Toggle(option.kind.label, isOn: Binding(
                        get: { post?.kind == option.kind },
                        set: { _ in post?.setKind(option.kind) }
                    ))
                    .keyboardShortcut(option.key)
                    .disabled(!state.canAct)
                }
            }
            Button(post?.isStarred == true ? "Unstar" : "Star") { post?.toggleStar() }
                .keyboardShortcut("d")
                .disabled(!state.canAct)
            Divider()
            Button("Delete") { post?.delete() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!state.canDelete)
            Divider()
            Button("Unfinished Deletes…") { post?.openUnfinishedDeletes() }
                .disabled(!state.canOpenUnfinishedDeletes)
        }
    }

    private static let typeKeys: [(kind: PostKind, key: KeyEquivalent)] = [
        (.idea, "1"), (.learning, "2"), (.quote, "3"), (.untyped, "0"),
    ]
}
#endif
