import SwiftData
import SwiftUI

/// One post, editable in place. Text edits are saved when you leave the screen or the app.
struct PostDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(UndoDelete.self) private var undoDelete
    let post: Post
    @State private var text: String

    init(post: Post) {
        self.post = post
        _text = State(initialValue: post.text)
    }

    var body: some View {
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
                    if post.history.contains(where: { $0.kind == .edited }) {
                        Text("Edited \(post.updatedAt.formatted(date: .abbreviated, time: .shortened))")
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
                    undoDelete.delete(post, in: context)
                    dismiss()
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
        .onDisappear(perform: commit)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { commit() }
        }
    }

    private func commit() {
        try? post.edit(text: text, now: .now, in: context)
    }
}
