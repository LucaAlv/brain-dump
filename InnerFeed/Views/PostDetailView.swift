import SwiftData
import SwiftUI

/// One post, editable in place. Text edits are saved when you leave the screen or the app.
///
/// The post is looked up by id, so an edit or delete from another device reaches the open screen: a new text
/// replaces the field while you have not typed in it, and the screen closes once the post is deleted or hidden
/// for its undo window. What you typed is saved into a hidden post, so an undo of that delete keeps it.
struct PostDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(UndoDelete.self) private var undoDelete
    @Environment(\.undoManager) private var undoManager
    private let id: UUID
    @Query private var live: [Post]
    @State private var text = ""
    /// The text the field last showed from the store, which tells your typing apart from an edit that synced in.
    @State private var shown = ""

    #if os(macOS)
    /// The window's focus, so Return or ⌘E can focus the text and Esc can hand focus back to the list.
    private var focus: FocusState<MacFocus?>.Binding
    /// Set to this post's id to focus its text once it is showing.
    @Binding private var editRequest: UUID?

    init(id: UUID, focus: FocusState<MacFocus?>.Binding, editRequest: Binding<UUID?>) {
        self.id = id
        self.focus = focus
        _editRequest = editRequest
        _live = Query(filter: Post.visiblePredicate(id: id))
    }
    #else
    init(id: UUID) {
        self.id = id
        _live = Query(filter: Post.visiblePredicate(id: id))
    }
    #endif

    var body: some View {
        Group {
            if let post = live.first { content(post) }
        }
        .onChange(of: live.first?.text, initial: true) { _, stored in
            // Take a new text only while you haven't typed, and only if it differs from the field beyond the
            // space a save trims, so your own save never strips a space you just typed.
            guard let stored, !Post.hasTyping(text, over: shown), Post.hasTyping(stored, over: text) else { return }
            text = stored
            shown = stored
        }
        #if os(macOS)
        // No dismiss() here: in a window's root view it closes the window. The timeline's selection moves on.
        .onChange(of: editRequest, initial: true) { _, request in
            guard request == id, !live.isEmpty else { return }
            editRequest = nil
            // The field may have only just appeared; focus it on the next update.
            Task { focus.wrappedValue = .editor }
        }
        .onChange(of: focus.wrappedValue) { old, new in
            if old == .editor, new != .editor { commit() }
        }
        // Quitting while typing neither takes focus from the field nor reliably runs onDisappear.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in commit() }
        #else
        .onChange(of: live.isEmpty, initial: true) { _, gone in
            if gone { dismiss() }
        }
        #endif
        .onDisappear(perform: commit)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { commit() }
        }
    }

    #if os(macOS)
    private func content(_ post: Post) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                editor(post)

                ForEach(Array(post.photos.enumerated()), id: \.element.id) { index, photo in
                    if let image = Thumbnail.image(
                        for: photo.imageData, key: photo.id.uuidString, maxPixelSize: MacLayout.detailPhotoPixels
                    ) {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: MacLayout.detailPhotoMaxHeight, alignment: .leading)
                            .clipShape(.rect(cornerRadius: 10))
                            .accessibilityElement()
                            .accessibilityLabel("Photo \(index + 1) of \(post.photos.count)")
                    }
                }

                KindChips(kind: Binding(get: { post.kind }, set: { kind in
                    save("retype") { try post.setKind(kind, now: .now, in: context) }
                }))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Posted \(post.createdAt.formatted(date: .complete, time: .shortened))")
                    if let edited = post.lastEditedAt {
                        Text("Edited \(edited.formatted(date: .abbreviated, time: .shortened))")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: MacLayout.detailMaxWidth, alignment: .leading)
            .padding(MacLayout.detailPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    save("star") { try post.setStarred(!post.isStarred, now: .now, in: context) }
                } label: {
                    Label(post.isStarred ? "Unstar" : "Star", systemImage: post.isStarred ? "star.fill" : "star")
                }
                .help(post.isStarred ? "Unstar (⌘D)" : "Star (⌘D)")
                Button {
                    commit()
                    withAnimation { undoDelete.delete(post, in: context, undoManager: undoManager) }
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .help("Delete (⌘⌫)")
            }
        }
    }

    /// The post's text: reads as plain text, with a faint background only while you edit it. Return adds a
    /// line; Esc saves and goes back to the list.
    private func editor(_ post: Post) -> some View {
        let editing = focus.wrappedValue == .editor
        return TextEditor(text: $text)
            .font(.title3)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .focused(focus, equals: .editor)
            .onExitCommand {
                commit()
                focus.wrappedValue = .list
            }
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(post.photos.isEmpty ? "Text" : "Add a caption")
                        .font(.title3)
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
            }
            .padding(6)
            .background(editing ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
            .padding(-6)
            .accessibilityLabel(post.photos.isEmpty ? "Text" : "Caption")
    }

    private func save(_ operation: String, _ change: () throws -> Void) {
        do {
            try change()
        } catch {
            AppLog.failure(AppLog.save, operation, reason: "saveFailed", error: error)
        }
    }
    #else

    private func content(_ post: Post) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                TextField(post.photos.isEmpty ? "Text" : "Add a caption", text: $text, axis: .vertical)
                    .font(.title3)

                if !post.photos.isEmpty {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(post.photos) { photo in
                            Color.clear
                                .aspectRatio(1, contentMode: .fit)
                                .overlay {
                                    if let image = Thumbnail.image(for: photo.imageData, key: photo.id.uuidString, maxPixelSize: 900) {
                                        Image(decorative: image, scale: 1).resizable().scaledToFill()
                                    }
                                }
                                .clipShape(.rect(cornerRadius: 12))
                        }
                    }
                }

                KindChips(kind: Binding(get: { post.kind }, set: { try? post.setKind($0, now: .now, in: context) }))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Posted \(post.createdAt.formatted(date: .complete, time: .shortened))")
                    if let edited = post.lastEditedAt {
                        Text("Edited \(edited.formatted(date: .abbreviated, time: .shortened))")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle(post.kind == .untyped ? "Post" : post.kind.label)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem {
                Button {
                    try? post.setStarred(!post.isStarred, now: .now, in: context)
                } label: {
                    Label(post.isStarred ? "Unstar" : "Star", systemImage: post.isStarred ? "star.fill" : "star")
                }
                .tint(post.isStarred ? .yellow : nil)
            }
            ToolbarItem {
                Button(role: .destructive) {
                    commit()
                    // Hiding the post empties `live`, which closes the screen.
                    undoDelete.delete(post, in: context)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }

    #endif

    /// Saves what you typed, if anything, into the post while it's still stored, hidden or not.
    private func commit() {
        #if os(macOS)
        do {
            guard let post = try live.first ?? Post.withID(id, in: context) else { return }
            try post.edit(text: text, typedOver: shown, now: .now, in: context)
        } catch {
            AppLog.failure(AppLog.save, "editText", reason: "saveFailed", error: error)
        }
        #else
        guard let post = live.first ?? (try? Post.withID(id, in: context)) else { return }
        try? post.edit(text: text, typedOver: shown, now: .now, in: context)
        #endif
        shown = text
    }
}
