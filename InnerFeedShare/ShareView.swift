import SwiftUI

/// The share sheet: an optional note over what was shared, and Post. Looks like the app's composer, and like
/// it opens with the keyboard up. Closes only once the post is saved.
struct ShareView: View {
    @Bindable var model: ShareModel
    let onSaved: () -> Void
    let onCancel: () -> Void
    @State private var askingToDiscard = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("New post")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
        .task {
            focused = true
            await model.start()
        }
        .onChange(of: model.message) { _, message in
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
        .alert("Discard this note?", isPresented: $askingToDiscard) {
            Button("Discard Note", role: .destructive, action: onCancel)
            Button("Keep Editing", role: .cancel) {}
        }
    }

    @ViewBuilder private var content: some View {
        if case .blocked(let reason) = model.phase {
            Text(reason)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    TextField("Add a note", text: $model.note, axis: .vertical)
                        .font(.title3)
                        // The app's caret: an extension has the system's tint unless told otherwise.
                        .tint(Color(.accent))
                        .focused($focused)
                        .disabled(model.phase == .saving)
                    if model.phase == .loading {
                        placeholder
                    } else {
                        SharedContentPreview(content: model.content)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.never)
            .safeAreaInset(edge: .bottom) { messageBar }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            if case .blocked = model.phase {
                Button("Close", action: onCancel)
            } else {
                Button("Cancel") {
                    if model.hasNote { askingToDiscard = true } else { onCancel() }
                }
                .disabled(model.phase == .saving || model.phase == .saved)
            }
        }
        switch model.phase {
        case .blocked:
            ToolbarItem(placement: .confirmationAction) { EmptyView() }
        case .saving, .saved:
            ToolbarItem(placement: .confirmationAction) {
                ProgressView().accessibilityLabel("Saving")
            }
        case .loading, .ready:
            ToolbarItem(placement: .confirmationAction) {
                Button("Post", action: post)
                    .fontWeight(.semibold)
                    .disabled(model.phase != .ready)
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
    }

    /// Holds the content's place while it loads: a tile per photo, or a line for a link or text.
    private var placeholder: some View {
        Group {
            if model.expectedPhotos > 0 {
                HStack(spacing: PhotoStrip.spacing) {
                    ForEach(0..<model.expectedPhotos, id: \.self) { _ in PhotoTile(image: nil) }
                }
            } else {
                Text("The title of a shared page").redacted(reason: .placeholder)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }

    @ViewBuilder private var messageBar: some View {
        if let message = model.message {
            Text(message)
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.vertical, 12)
                .background(.bar)
        }
    }

    private func post() {
        Task {
            if await model.post() { onSaved() }
        }
    }
}

/// What the post will hold besides the note, in the order a post shows it.
private struct SharedContentPreview: View {
    let content: SharedContent

    var body: some View {
        if let text = content.text {
            Text(text)
                .lineLimit(4)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Shared text: \(text)")
        }
        if content.title != nil || content.link != nil {
            VStack(alignment: .leading, spacing: 2) {
                if let title = content.title {
                    Text(title).lineLimit(2)
                }
                if let link = content.link {
                    Text(link.absoluteString)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Shared link: \([content.title, content.link?.absoluteString].compactMap(\.self).joined(separator: ", "))")
        }
        if !content.photos.isEmpty {
            PhotoStrip(photos: content.photos)
        }
    }
}

/// The photos in one row. Four fit the narrowest iPhone.
private struct PhotoStrip: View {
    static let spacing: CGFloat = 6
    let photos: [PreparedPhoto]

    var body: some View {
        HStack(spacing: Self.spacing) {
            ForEach(photos, id: \.id) { photo in
                PhotoTile(image: Thumbnail.image(for: photo.data, key: "share-\(photo.id)", maxPixelSize: 216))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(AttributedString(localized: "^[\(photos.count) photo](inflect: true)")))
        .accessibilityAddTraits(.isImage)
    }
}
