import PhotosUI
import SwiftData
import SwiftUI

/// The capture sheet. Opens with the keyboard up; typing and one tap on Post is the whole flow.
/// The text survives dismissing the sheet as a draft and is cleared once posted.
///
/// Photos come from the Photos picker and, on the Mac, from Choose Files… and drops, all under one cap of
/// `Post.maxPhotos` (`ComposerPhotos`). Anything that doesn't fit or can't be read says so under the photos.
struct ComposerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ComposerRouter.self) private var router
    /// The window this composer belongs to, for the router.
    let window: UUID
    /// Called with the new post's id once it's saved.
    var onPost: (UUID) -> Void = { _ in }
    @AppStorage("composerDraft") private var draft = ""
    @State private var kind = PostKind.untyped
    @State private var isStarred = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var photos = ComposerPhotos()
    /// Photo loads still running (picker, files, drops). Post waits until there are none.
    @State private var loadsInFlight = 0
    /// One short note about photos that didn't make it, or about a save that failed. Cleared by
    /// the next add or remove.
    @State private var note: AttributedString?
    @FocusState private var focused: Bool
    #if os(macOS)
    @State private var selection: TextSelection?
    @State private var caret = ComposerCaret()
    @State private var choosingFiles = false
    @State private var dropTargeted = false
    #endif

    private var canPost: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !photos.all.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    textField
                        .font(.title3)
                        .lineLimit(4...)
                        .focused($focused)

                    if !photos.all.isEmpty || loadsInFlight > 0 {
                        photoRow
                    }
                    if let note {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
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
                        .disabled(!canPost || loadsInFlight > 0)
                        .keyboardShortcut(.return, modifiers: .command)
                }
            }
            .onChange(of: pickerItems) { _, items in
                photos.pickerSelectionChanged()
                Task { await load(items) }
            }
            .task { focusText() }
            // A compose request while the sheet is up (say, from the lock screen) brings the keyboard back.
            .onChange(of: router.lastRequest) { _, request in
                if request?.window == window { focusText() }
            }
            #if os(macOS)
            // Has to follow the focus: AppKit selects all the text as the field gains it.
            .onChange(of: focused) { _, focused in
                if caret.focusChanged(to: focused) { selection = TextSelection(insertionPoint: draft.endIndex) }
            }
            #endif
            .onAppear { router.composerAppeared(in: window) }
            .onDisappear { router.composerDisappeared(in: window) }
            #if os(macOS)
            .fileImporter(isPresented: $choosingFiles, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    Task { await addFiles(urls) }
                case .failure(let error):
                    AppLog.failure(AppLog.photos, "chooseFiles", reason: "readFailed", error: error)
                    note = Self.couldNotAdd(files: 1)
                }
            }
            .dropDestination(for: DroppedImage.self) { items, _ in
                guard photos.all.count < Post.maxPhotos else {
                    note = Self.onlyFour
                    return false
                }
                Task { await addDropped(items) }
                return true
            } isTargeted: { dropTargeted = $0 }
            .overlay {
                if dropTargeted {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.accentColor, lineWidth: 3)
                        .padding(4)
                        .allowsHitTesting(false)
                }
            }
            #endif
        }
    }

    private var textField: some View {
        #if os(macOS)
        TextField("What's on your mind?", text: $draft, selection: $selection, axis: .vertical)
        #else
        TextField("What's on your mind?", text: $draft, axis: .vertical)
        #endif
    }

    private func focusText() {
        #if os(macOS)
        caret.focusRequested(alreadyFocused: focused)
        #endif
        focused = true
    }

    private var photoRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(photos.all.enumerated()), id: \.element.id) { index, photo in
                    PhotoTile(image: Thumbnail.image(for: photo.data, key: "draft-\(photo.id)", maxPixelSize: 240), side: 88)
                        .overlay(alignment: .topTrailing) {
                            Button {
                                remove(at: index)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.6))
                                    .font(.title3)
                            }
                            .buttonStyle(.plain)
                            .disabled(!photos.canRemove(at: index))
                            // The icon's own colours hide the usual disabled dimming.
                            .opacity(photos.canRemove(at: index) ? 1 : 0.4)
                            .padding(4)
                            .accessibilityLabel("Remove photo")
                        }
                }
                if loadsInFlight > 0 {
                    ProgressView().frame(width: 88, height: 88)
                }
            }
        }
    }

    private var accessoryBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            KindChips(kind: $kind)
            HStack(spacing: 20) {
                // 0 would mean no limit to the picker, so it is disabled instead once the files fill the post.
                PhotosPicker(selection: $pickerItems, maxSelectionCount: max(1, photos.pickerLimit), matching: .images) {
                    Label("Photos", systemImage: "photo.on.rectangle")
                }
                .disabled(photos.pickerLimit == 0)
                #if os(macOS)
                // The Mac draws the picker as a bordered button; plain keeps it in line with the icons beside it.
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .help("Photos")
                #endif
                #if os(macOS)
                Button {
                    choosingFiles = true
                } label: {
                    Label("Choose Files…", systemImage: "doc.badge.plus")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .help("Choose Files…")
                .disabled(photos.all.count >= Post.maxPhotos)
                #endif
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

    // MARK: photos

    private func remove(at index: Int) {
        if case .picked(let pickerIndex) = photos.remove(at: index) {
            pickerItems.remove(at: pickerIndex)
        }
        note = nil
    }

    private func load(_ items: [PhotosPickerItem]) async {
        loadsInFlight += 1
        defer { loadsInFlight -= 1 }
        var loaded: [(pickerIndex: Int, photo: PreparedPhoto)] = []
        var failed = 0
        for (index, item) in items.enumerated() {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw CocoaError(.fileReadUnknown)
                }
                guard let prepared = await Self.prepare(data) else {
                    AppLog.failure(AppLog.photos, "pickPhoto", reason: "notAnImage")
                    failed += 1
                    continue
                }
                loaded.append((pickerIndex: index, photo: prepared))
            } catch {
                AppLog.failure(AppLog.photos, "pickPhoto", reason: "loadFailed", error: error)
                failed += 1
            }
        }
        // A newer selection may have started while these loaded; only the latest one counts.
        guard items == pickerItems else { return }
        let trimmed = photos.replacePicked(loaded)
        if failed > 0 {
            note = AttributedString(localized: "Couldn't add ^[\(failed) photo](inflect: true) from Photos")
        } else if trimmed > 0 {
            note = AttributedString(localized: "Removed ^[\(trimmed) file](inflect: true) to stay at \(Post.maxPhotos) photos")
        } else {
            note = nil
        }
    }

    private nonisolated static func prepare(_ data: Data) async -> PreparedPhoto? {
        await Task.detached(priority: .userInitiated) { PreparedPhoto(imageData: data) }.value
    }

    private static var onlyFour: AttributedString {
        AttributedString(localized: "Only \(Post.maxPhotos) photos per post")
    }

    private static func couldNotAdd(files count: Int) -> AttributedString {
        AttributedString(localized: "Couldn't add ^[\(count) file](inflect: true)")
    }

    /// Adds what fits and says what didn't.
    private func finishAdding(_ prepared: [PreparedPhoto], failed: Int, overCap: Int) {
        let dropped = photos.add(prepared) + overCap
        if failed > 0 {
            note = Self.couldNotAdd(files: failed)
        } else if dropped > 0 {
            note = Self.onlyFour
        } else {
            note = nil
        }
    }

    #if os(macOS)
    /// Reads only as many files as there is room for, one at a time off the main actor, each inside its own
    /// security-scoped access.
    private func addFiles(_ urls: [URL]) async {
        let room = max(0, Post.maxPhotos - photos.all.count)
        let taken = Array(urls.prefix(room))
        loadsInFlight += 1
        defer { loadsInFlight -= 1 }
        var prepared: [PreparedPhoto] = []
        for url in taken {
            if let photo = await Self.prepareFile(url) { prepared.append(photo) }
        }
        finishAdding(prepared, failed: taken.count - prepared.count, overCap: urls.count - taken.count)
    }

    private nonisolated static func prepareFile(_ url: URL) async -> PreparedPhoto? {
        await Task.detached(priority: .userInitiated) {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                AppLog.failure(AppLog.photos, "chooseFiles", reason: access ? "readFailed" : "noAccess", error: error)
                return nil
            }
            guard let photo = PreparedPhoto(imageData: data) else {
                AppLog.failure(AppLog.photos, "chooseFiles", reason: "notAnImage")
                return nil
            }
            return photo
        }.value
    }

    private func addDropped(_ items: [DroppedImage]) async {
        let room = max(0, Post.maxPhotos - photos.all.count)
        let taken = Array(items.prefix(room))
        loadsInFlight += 1
        defer { loadsInFlight -= 1 }
        var prepared: [PreparedPhoto] = []
        for item in taken {
            if let photo = await Self.prepare(item.data) {
                prepared.append(photo)
            } else {
                AppLog.failure(AppLog.photos, "dropImage", reason: "notAnImage")
            }
        }
        finishAdding(prepared, failed: taken.count - prepared.count, overCap: items.count - taken.count)
    }
    #endif

    private func post() {
        do {
            guard let created = try Post.create(text: draft, photos: photos.all, kind: kind, isStarred: isStarred, now: .now, in: context)
            else { return }
            onPost(created.id)
            draft = ""
            dismiss()
        } catch {
            // The draft and photos stay, and the failed post is gone, so tapping Post again saves one post.
            AppLog.failure(AppLog.save, "createPost", reason: "saveFailed", error: error)
            note = AttributedString(localized: "Couldn't save the post. Tap Post to try again.")
        }
    }
}

#if os(macOS)
/// An image dropped on the composer: a file from Finder, copied so it outlives the drop, or image data,
/// as Photos may send.
nonisolated struct DroppedImage: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            DroppedImage(data: try Data(contentsOf: received.file))
        }
        DataRepresentation(importedContentType: .image) { DroppedImage(data: $0) }
    }
}
#endif
