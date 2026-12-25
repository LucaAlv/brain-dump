#if os(macOS)
import SwiftData
import SwiftUI

/// The Mac window: the day-grouped timeline on the left, the selected post on the right, with every post
/// action on the keyboard, the Post menu and the rows' context menu.
struct MacTimelineView: View {
    let posts: [Post]
    /// The posts in Unfinished Deletes.
    let strandedPosts: [Post]
    /// Looks at their age again.
    let recheckAge: () -> Void
    let window: UUID
    @Binding var composing: Bool

    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @Environment(ComposerRouter.self) private var router
    @Environment(UndoDelete.self) private var undoDelete
    @State private var selection: UUID?
    /// The post whose text should take focus once its detail is showing (Return, ⌘E, Edit Text).
    @State private var editRequest: UUID?
    /// The post just made with ⌘N, to scroll to once the list shows it.
    @State private var scrollTarget: UUID?
    @State private var sheets = MacSheet()
    /// The post last restored in Unfinished Deletes, to select once that sheet closes.
    @State private var restored: UUID?
    @FocusState private var focus: MacFocus?

    var body: some View {
        NavigationSplitView {
            listColumn
                .navigationSplitViewColumnWidth(
                    min: MacLayout.listWidth.min, ideal: MacLayout.listWidth.ideal, max: MacLayout.listWidth.max
                )
                .toolbar {
                    if !strandedPosts.isEmpty {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Unfinished Deletes", systemImage: "arrow.up.trash") { sheets.openUnfinishedDeletes() }
                                .help("Unfinished Deletes")
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("New Post", systemImage: "square.and.pencil") { router.openComposer(in: window) }
                            .help("New Post (⌘N)")
                    }
                }
        } detail: {
            detailColumn
        }
        .navigationTitle("Inner Feed")
        // The list keeps the keyboard after the last sheet closes, so ↓ and the Post shortcuts work at once.
        .sheet(item: sheet, onDismiss: sheetClosed) { sheet in
            Group {
                switch sheet {
                case .composer:
                    ComposerView(window: window, onPost: { scrollTarget = $0 })
                        .frame(minWidth: MacLayout.composerMinSize.width, minHeight: MacLayout.composerMinSize.height)
                case .unfinishedDeletes:
                    NavigationStack {
                        UnfinishedDeletesView(
                            posts: strandedPosts, window: window, recheckAge: recheckAge, onRestore: { restored = $0 }
                        )
                    }
                    .frame(
                        minWidth: MacLayout.unfinishedDeletesMinSize.width,
                        minHeight: MacLayout.unfinishedDeletesMinSize.height
                    )
                }
            }
            .onAppear { sheets.appeared(sheet) }
        }
        .onChange(of: router.lastRequest) { _, request in
            if request?.window == window { sheets.composerRequested() }
        }
        .onChange(of: shownSheet) { previous, _ in
            guard previous == .unfinishedDeletes, let restored else { return }
            selection = restored
            self.restored = nil
        }
        .focusedSceneValue(\.postCommands, commands)
        .onChange(of: posts.map(\.id)) { previous, current in
            let kept = TimelineSelection.keep(selection, previous: previous, current: current)
            if kept != selection {
                selection = kept
                // The post being edited went (deleted on another device): back to the list.
                if focus == .editor { focus = .list }
            }
        }
        .onAppear {
            // defaultFocus alone leaves the window with no focused view at launch; ↓ would do nothing.
            Task { if focus == nil { focus = .list } }
            undoDelete.onRestore = { id in
                selection = id
                focus = .list
            }
        }
    }

    // MARK: sheets

    private var shownSheet: MacSheet.Sheet? { sheets.shown(isComposing: composing) }

    private var sheet: Binding<MacSheet.Sheet?> {
        Binding(
            get: { shownSheet },
            set: { if $0 == nil, sheets.dismissed(isComposing: composing) == .composer { composing = false } }
        )
    }

    private func sheetClosed() {
        sheets.closed()
        if sheets.listGetsKeyboard(isComposing: composing) { focus = .list }
    }

    // MARK: list

    private var listColumn: some View {
        ScrollViewReader { proxy in
            List(selection: $selection) {
                ForEach(TimelineDay.group(posts)) { day in
                    Section(TimelineView.title(for: day.day)) {
                        ForEach(day.posts) { post in
                            PostRow(post: post).tag(post.id).id(post.id)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .focused($focus, equals: .list)
            .defaultFocus($focus, .list)
            .contextMenu(forSelectionType: UUID.self) { ids in
                if let id = ids.first, let post = post(id) { rowMenu(post) }
            } primaryAction: { ids in
                if let id = ids.first { edit(id) }
            }
            .onDeleteCommand { if let post = selectedPost { delete(post) } }
            .animation(.default, value: posts.map(\.id))
            .onChange(of: posts.map(\.id)) { _, ids in
                guard let target = scrollTarget, ids.contains(target) else { return }
                scrollTarget = nil
                withAnimation { proxy.scrollTo(target, anchor: .top) }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if undoDelete.pending != nil {
                UndoCapsule().padding(.horizontal).padding(.bottom, 8)
            }
        }
        .animation(.snappy, value: undoDelete.pending != nil)
    }

    /// The clicked row's menu. Its actions act on that row, not the selection, except Edit Text, which
    /// selects it first.
    @ViewBuilder private func rowMenu(_ post: Post) -> some View {
        Button("Edit Text") { edit(post.id) }
        Picker("Type", selection: Binding(get: { post.kind }, set: { setKind($0, of: post) })) {
            ForEach(PostKind.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
        }
        Button {
            toggleStar(post)
        } label: {
            Label(post.isStarred ? "Unstar" : "Star", systemImage: post.isStarred ? "star.slash" : "star")
        }
        Divider()
        Button(role: .destructive) {
            delete(post)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    // MARK: detail

    @ViewBuilder private var detailColumn: some View {
        if posts.isEmpty {
            ContentUnavailableView(
                "Nothing captured yet",
                systemImage: "bubble.left.and.text.bubble.right",
                description: Text(emptyMessage)
            )
        } else if let selection {
            PostDetailView(id: selection, focus: $focus, editRequest: $editRequest)
                .id(selection)
        } else {
            ContentUnavailableView("No post selected", systemImage: "text.alignleft")
        }
    }

    private var emptyMessage: String {
        switch StoreSync.current {
        case .cloudKit:
            "Posts from your iPhone appear here when this Mac syncs with iCloud. Press ⌘N to post your first thought."
        case .off:
            "This Mac isn't syncing with iCloud. Press ⌘N to post your first thought."
        }
    }

    // MARK: actions

    private var selectedPost: Post? { selection.flatMap(post) }

    private func post(_ id: UUID) -> Post? { posts.first { $0.id == id } }

    private var commands: PostCommands {
        let post = selectedPost
        return PostCommands(
            id: post?.id,
            kind: post?.kind ?? .untyped,
            isStarred: post?.isStarred ?? false,
            isComposing: composing,
            isEditingText: focus == .editor,
            isShowingUnfinishedDeletes: shownSheet == .unfinishedDeletes,
            hasUnfinishedDeletes: !strandedPosts.isEmpty,
            edit: { if let post { edit(post.id) } },
            setKind: { kind in if let post { setKind(kind, of: post) } },
            toggleStar: { if let post { toggleStar(post) } },
            delete: { if let post { delete(post) } },
            openUnfinishedDeletes: { sheets.openUnfinishedDeletes() }
        )
    }

    /// Selects the post and moves focus to its text once its detail is showing.
    private func edit(_ id: UUID) {
        selection = id
        editRequest = id
    }

    private func setKind(_ kind: PostKind, of post: Post) {
        do {
            try post.setKind(kind, now: .now, in: context)
        } catch {
            AppLog.failure(AppLog.save, "retype", reason: "saveFailed", error: error)
        }
    }

    private func toggleStar(_ post: Post) {
        do {
            try post.setStarred(!post.isStarred, now: .now, in: context)
        } catch {
            AppLog.failure(AppLog.save, "star", reason: "saveFailed", error: error)
        }
    }

    private func delete(_ post: Post) {
        withAnimation { undoDelete.delete(post, in: context, undoManager: undoManager) }
    }
}
#endif
