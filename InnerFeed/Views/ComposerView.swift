import PhotosUI
import SwiftData
import SwiftUI

/// The capture sheet. Opens with the keyboard up; typing and one tap on Post is the whole flow.
/// The text survives dismissing the sheet as a draft and is cleared once posted.
struct ComposerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ComposerRouter.self) private var router
    /// The window this composer belongs to, for the router.
    let window: UUID
    @AppStorage("composerDraft") private var draft = ""
    @State private var kind = PostKind.untyped
    @State private var isStarred = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var photos: [PreparedPhoto] = []
    @State private var loadingPhotos = false
    @FocusState private var focused: Bool

    private var canPost: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !photos.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    TextField("What's on your mind?", text: $draft, axis: .vertical)
                        .font(.title3)
                        .lineLimit(4...)
                        .focused($focused)

                    if !photos.isEmpty || loadingPhotos {
                        photoRow
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.never)
            .safeAreaInset(edge: .bottom) { accessoryBar }
            .navigationTitle("New post")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Post", action: post)
                        .fontWeight(.semibold)
                        .disabled(!canPost || loadingPhotos)
                        .keyboardShortcut(.return, modifiers: .command)
                }
            }
            .onChange(of: pickerItems) { _, items in
                Task { await load(items) }
            }
            .task { focused = true }
            // A compose request while the sheet is up (say, from the lock screen) brings the keyboard back.
            .onChange(of: router.lastRequest) { _, request in
                if request?.window == window { focused = true }
            }
            .onAppear { router.composerAppeared(in: window) }
            .onDisappear { router.composerDisappeared(in: window) }
        }
    }

    private var photoRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(photos.enumerated()), id: \.offset) { index, photo in
                    PhotoTile(image: Thumbnail.image(for: photo.data, key: "draft-\(index)-\(photo.data.count)", maxPixelSize: 240), side: 88)
                        .overlay(alignment: .topTrailing) {
                            Button {
                                pickerItems.remove(at: index)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.6))
                                    .font(.title3)
                            }
                            .buttonStyle(.plain)
                            .padding(4)
                            .accessibilityLabel("Remove photo")
                        }
                }
                if loadingPhotos {
                    ProgressView().frame(width: 88, height: 88)
                }
            }
        }
    }

    private var accessoryBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            KindChips(kind: $kind)
            HStack(spacing: 20) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: Post.maxPhotos, matching: .images) {
                    Label("Photos", systemImage: "photo.on.rectangle")
                }
                Button {
                    isStarred.toggle()
                } label: {
                    Label(isStarred ? "Starred" : "Star", systemImage: isStarred ? "star.fill" : "star")
                        .foregroundStyle(isStarred ? .yellow : .accentColor)
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .labelStyle(.iconOnly)
            .font(.title3)
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func load(_ items: [PhotosPickerItem]) async {
        loadingPhotos = true
        defer { loadingPhotos = false }
        var loaded: [PreparedPhoto] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let prepared = await Task.detached(priority: .userInitiated) { PreparedPhoto(imageData: data) }.value
            if let prepared { loaded.append(prepared) }
        }
        // A newer selection may have started while these loaded; only the latest one counts.
        guard items == pickerItems else { return }
        photos = loaded
    }

    private func post() {
        guard (try? Post.create(text: draft, photos: photos, kind: kind, isStarred: isStarred, now: .now, in: context)) != nil
        else { return }
        draft = ""
        dismiss()
    }
}
