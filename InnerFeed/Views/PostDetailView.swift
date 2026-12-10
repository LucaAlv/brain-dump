import SwiftData
import SwiftUI

/// One post, editable in place. Text edits are saved when you leave the screen or the app.
///
/// The post is looked up by id, so an edit or delete from another device reaches the open screen: a new text
/// replaces the field while you have not typed in it, and the screen closes, saving nothing, once the post is
/// deleted or hidden for its undo window.
struct PostDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(UndoDelete.self) private var undoDelete
    @Query private var live: [Post]
    @State private var text = ""
    /// The text the field last showed from the store, which tells your typing apart from an edit that synced in.
    @State private var shown = ""

    init(id: UUID) {
        _live = Query(filter: Post.visiblePredicate(id: id))
    }

    var body: some View {
        Group {
            if let post = live.first { content(post) }
        }
        .onChange(of: live.first?.text, initial: true) { _, stored in
            guard let stored, text == shown else { return }
            text = stored
            shown = stored
        }
        .onChange(of: live.isEmpty) { _, gone in
            if gone { dismiss() }
        }
        .onDisappear(perform: commit)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { commit() }
        }
    }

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

    /// Saves what you typed, if anything, and only while the post is still there to save it to.
    private func commit() {
        guard let post = live.first else { return }
        try? post.edit(text: text, typedOver: shown, now: .now, in: context)
        shown = text
    }
}
