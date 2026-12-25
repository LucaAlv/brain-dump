import SwiftData
import SwiftUI

/// The home screen: every post, newest first, grouped by day, with the composer one tap away.
struct TimelineView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: Post.visiblePredicate, sort: \Post.createdAt, order: .reverse) private var posts: [Post]
    @Query(filter: Post.hiddenPredicate) private var hiddenPosts: [Post]
    /// Set to look at the hidden posts' age again for Unfinished Deletes, which time alone doesn't do. Nil
    /// until the launch sweep is done, so what this install is about to delete never shows up there.
    @State private var checkedAt: Date?
    @State private var undoDelete = UndoDelete()
    @Environment(ComposerRouter.self) private var router
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.scenePhase) private var scenePhase
    /// This window's id, so a compose request opens the composer here and not in every window.
    @State private var window = UUID()

    var body: some View {
        layout
            .environment(undoDelete)
            .onOpenURL { router.handle($0, in: window) }
            .onAppear { router.windowBecameActive(window) }
            .onChange(of: appearsActive) { _, active in
                if active {
                    router.windowBecameActive(window)
                    recheckAge()
                }
        
    }
        .onDisappear { router.windowClosed(window) }
        // Runs after the sheet has seen the flag change, so a retried open reaches it as a new `true`.
        .onChange(of: router.isComposing(in: window)) { router.retryPendingOpen() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { recheckAge() }
        }
        .task {
            try? Post.sweepDeletions(now: .now, install: InstallID.current, in: context)
            checkedAt = .now
        }
    }

    /// The posts in Unfinished Deletes, by the time now, as its actions judge them. By the last check, an
    /// app left open for over a day would take a new delete for one a day ahead.
    private var strandedPosts: [Post] {
        checkedAt == nil ? [] : Post.stranded(hiddenPosts, now: .now)
    }

    /// On each return to the app, so a request that has crossed the day meanwhile shows up, and when an
    /// action finds its post no longer stranded, so the row leaves.
    private func recheckAge() {
        if checkedAt != nil { checkedAt = .now }
    }

    #if os(macOS)
    private var layout: some View {
        MacTimelineView(
            posts: posts, strandedPosts: strandedPosts, recheckAge: recheckAge, window: window, composing: composing
        )
    }
    #else
    private var layout: some View {
        NavigationStack {
            Group {
                if posts.isEmpty {
                    ContentUnavailableView(
                        "Nothing captured yet",
                        systemImage: "bubble.left.and.text.bubble.right",
                        description: Text("Tap the bar below to post your first thought.")
                    )
                } else {
                    list
                }
            }
            .navigationTitle("Inner Feed")
            .navigationDestination(for: UUID.self) { PostDetailView(id: $0) }
            .navigationDestination(for: UnfinishedDeletesRoute.self) { _ in
                UnfinishedDeletesView(posts: strandedPosts, window: window, recheckAge: recheckAge)
            }
            .toolbar {
                if !strandedPosts.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink(value: UnfinishedDeletesRoute()) {
                            Label("Unfinished Deletes", systemImage: "arrow.up.trash")
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { bottomBar }
            .sheet(isPresented: composing) { ComposerView(window: window) }
        }
    }

    private var list: some View {
        List {
            ForEach(TimelineDay.group(posts)) { day in
                Section(Self.title(for: day.day)) {
                    ForEach(day.posts) { post in
                        NavigationLink(value: post.id) { PostRow(post: post) }
                            .swipeActions(edge: .leading) { starButton(post).tint(.yellow) }
                            .swipeActions(edge: .trailing) { deleteButton(post) }
                            .contextMenu {
                                Picker("Type", selection: kindBinding(post)) {
                                    ForEach(PostKind.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                                }
                                starButton(post)
                                deleteButton(post)
                            }
                    }
                }
            }
        }
        .listStyle(.plain)
        .animation(.default, value: posts.map(\.id))
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if undoDelete.pending != nil {
                UndoCapsule()
            }
            Button {
                router.openComposer(in: window)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "square.and.pencil")
                    Text("What's on your mind?")
                    Spacer()
                }
                .font(.body)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .accessibilityLabel("New post")
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
        .animation(.snappy, value: undoDelete.pending != nil)
    }

    #endif

    private var composing: Binding<Bool> {
        Binding(
            get: { router.isComposing(in: window) },
            set: { if !$0 { router.composerDismissed(in: window) } }
        )
    }

    #if os(iOS)
    private func starButton(_ post: Post) -> some View {
        Button {
            try? post.setStarred(!post.isStarred, now: .now, in: context)
        } label: {
            Label(post.isStarred ? "Unstar" : "Star", systemImage: post.isStarred ? "star.slash" : "star")
        }
    }

    private func deleteButton(_ post: Post) -> some View {
        Button(role: .destructive) {
            withAnimation { undoDelete.delete(post, in: context) }
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private func kindBinding(_ post: Post) -> Binding<PostKind> {
        Binding(get: { post.kind }, set: { try? post.setKind($0, now: .now, in: context) })
    }

    #endif

    static func title(for day: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

/// "Post deleted · Undo", shown while the latest delete can be undone.
struct UndoCapsule: View {
    @Environment(\.modelContext) private var context
    @Environment(UndoDelete.self) private var undoDelete

    var body: some View {
        HStack {
            Text("Post deleted")
            Spacer()
            Button("Undo") {
                withAnimation { undoDelete.undo(in: context) }
            }
            .fontWeight(.semibold)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: .capsule)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

#Preview {
    TimelineView()
        .environment(ComposerRouter())
        .modelContainer(try! InnerFeedStore.inMemoryContainer())
}
