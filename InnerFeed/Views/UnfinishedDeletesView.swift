import SwiftData
import SwiftUI

/// The iPhone's route to Unfinished Deletes. A type of its own, since a post's route is its id.
struct UnfinishedDeletesRoute: Hashable {}

/// The posts whose delete no device finished, each shown whole, to restore or delete for good. The iPhone
/// pushes it, the Mac shows it as a sheet.
struct UnfinishedDeletesView: View {
    /// The stranded posts, latest request first.
    let posts: [Post]
    /// The window this list belongs to, for the router.
    let window: UUID
    /// Called when an action did nothing because its post is no longer stranded, so its row leaves.
    let recheckAge: () -> Void
    /// Called with the fresh copy's id after a restore.
    var onRestore: (UUID) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ComposerRouter.self) private var router
    /// The post whose Delete Now is waiting for an answer.
    @State private var confirming: UUID?
    @State private var failure: Failure?
    /// When the post restored last was made, since it may be far down the timeline.
    @State private var restoredDate: Date?

    private enum Failure {
        case restore, delete

        var title: String {
            switch self {
            case .restore: "Couldn't restore this post."
            case .delete: "Couldn't delete this post."
            }
        }
    }

    var body: some View {
        Group {
            if posts.isEmpty { empty } else { list }
        }
        .navigationTitle("Unfinished Deletes")
        .alert(failure?.title ?? "", isPresented: isSet($failure)) {
            Button("OK") {}
        } message: {
            Text("Nothing was changed.")
        }
        // The composer can't appear while a dialog or an alert is up, so a compose request closes them.
        .onChange(of: router.lastRequest) { _, request in
            guard request?.window == window else { return }
            confirming = nil
            failure = nil
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .onExitCommand { dismiss() }
        #endif
    }

    private var list: some View {
        List {
            VStack(alignment: .leading, spacing: 8) {
                Text("These posts were deleted on a device that hasn't finished removing them. If it comes back, they're deleted for good. Restore any you want to keep.")
                    .foregroundStyle(.secondary)
                restoredNote
            }
            .font(.subheadline)
            .padding(.vertical, 4)
            .listRowSeparator(.hidden, edges: .top)

            ForEach(posts) { post in
                UnfinishedDeleteRow(
                    post: post,
                    isConfirming: Binding(get: { confirming == post.id }, set: { confirming = $0 ? post.id : nil }),
                    restore: { restore(post) },
                    delete: { delete(post) }
                )
            }
        }
        #if os(iOS)
        .listStyle(.plain)
        #else
        .listStyle(.inset)
        #endif
        .animation(.default, value: posts.map(\.id))
    }

    private var empty: some View {
        ScrollView {
            VStack(spacing: 24) {
                restoredNote.font(.subheadline)
                ContentUnavailableView(
                    "Nothing waiting",
                    systemImage: "checkmark.circle",
                    description: Text("Posts appear here when a delete hasn't finished after a day.")
                )
            }
            .padding()
        }
    }

    @ViewBuilder private var restoredNote: some View {
        if let restoredDate {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
                Text(Self.restoredText(restoredDate))
            }
            .fontWeight(.medium)
        }
    }

    private static func restoredText(_ date: Date) -> String {
        "Restored to \(date.formatted(date: .long, time: .shortened))"
    }

    // MARK: actions

    private func restore(_ post: Post) {
        let date = post.createdAt
        restoredDate = nil
        do {
            guard let id = try Post.restoreStranded(post.id, now: .now, in: context) else { return recheckAge() }
            restoredDate = date
            AccessibilityNotification.Announcement(Self.restoredText(date)).post()
            onRestore(id)
        } catch {
            let reason = error is Post.StillArriving ? "stillArriving" : "saveFailed"
            AppLog.failure(AppLog.save, "restoreStranded", reason: reason, error: error)
            failure = .restore
        }
    }

    private func delete(_ post: Post) {
        restoredDate = nil
        do {
            if try !Post.deleteStranded(post.id, now: .now, in: context) { recheckAge() }
        } catch {
            AppLog.failure(AppLog.save, "deleteStranded", reason: "saveFailed", error: error)
            failure = .delete
        }
    }

    private func isSet<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}

/// One stranded post with its full text and every photo, since the choice is permanent and the row doesn't
/// open. Not a `PostRow`, which cuts both.
private struct UnfinishedDeleteRow: View {
    let post: Post
    @Binding var isConfirming: Bool
    let restore: () -> Void
    let delete: () -> Void

    var body: some View {
        // Reads the photos' data, which the list does only for the rows on screen.
        let hasFullyArrived = post.hasFullyArrived
        VStack(alignment: .leading, spacing: 12) {
            if !post.text.isEmpty {
                Text(post.text)
                    .textSelection(.enabled)
            }
            if !post.photos.isEmpty { photos }
            VStack(alignment: .leading, spacing: 4) {
                facts
                if let requested = post.deletionRequestedAt, requested <= .now {
                    Text("Deleted \(requested.formatted(date: .abbreviated, time: .shortened))")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            if !hasFullyArrived {
                // Not a Label: inside a list row, a Label pads its icon into a column.
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "icloud.and.arrow.down").accessibilityHidden(true)
                    Text("Not all of this post has arrived from iCloud")
                }
                .font(.footnote.weight(.medium))
            }
            buttons(canRestore: hasFullyArrived)
        }
        .padding(.vertical, 8)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        // Not a confirmationDialog: the iPhone shows that as a popover without its Cancel button.
        .alert("Delete \(name) for good?", isPresented: $isConfirming) {
            Button("Delete Now", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) {}
        } message: {
            switch StoreSync.current {
            case .cloudKit:
                Text("It's removed from all your devices, with its history and photos. This can't be undone.")
            case .off:
                Text("It's removed with its history and photos. This can't be undone.")
            }
        }
    }

    private var photos: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120, maximum: 160), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(Array(post.photos.enumerated()), id: \.element.id) { index, photo in
                let image = Thumbnail.image(for: photo.imageData, key: photo.id.uuidString, maxPixelSize: 480)
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if let image {
                            Image(decorative: image, scale: 1).resizable().scaledToFill()
                        } else {
                            Rectangle().fill(.quaternary)
                                .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
                        }
                    }
                    .clipShape(.rect(cornerRadius: 10))
                    // The filled image is larger than its tile, for touches and VoiceOver too.
                    .contentShape(.rect)
                    .contentShape(.accessibility, .rect)
                    .accessibilityElement()
                    .accessibilityLabel("Photo \(index + 1) of \(post.photos.count)\(image == nil ? ", missing" : "")")
            }
        }
    }

    /// The full posted date, the type and the star, on one line where they fit.
    private var facts: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                postedDate
                kindAndStar
            }
            VStack(alignment: .leading, spacing: 4) {
                postedDate
                HStack(spacing: 8) { kindAndStar }
            }
        }
    }

    private var postedDate: some View {
        Text("Posted \(post.createdAt.formatted(date: .complete, time: .shortened))")
    }

    @ViewBuilder private var kindAndStar: some View {
        if post.kind != .untyped {
            HStack(spacing: 3) {
                Image(systemName: post.kind.symbol)
                Text(post.kind.label)
            }
            .foregroundStyle(post.kind.tint)
        }
        if post.isStarred {
            Image(systemName: "star.fill")
                .foregroundStyle(.yellow)
                .accessibilityLabel("Starred")
        }
    }

    private func buttons(canRestore: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { buttonItems(canRestore: canRestore) }
            VStack(alignment: .leading, spacing: 8) { buttonItems(canRestore: canRestore) }
        }
    }

    /// Each has an explicit style: in an iPhone list row, one tap fires every button of the automatic style.
    @ViewBuilder private func buttonItems(canRestore: Bool) -> some View {
        Button(action: restore) { Text("Restore").frame(minHeight: Self.minLabelHeight) }
            .buttonStyle(.bordered)
            .disabled(!canRestore)
            .accessibilityLabel("Restore \(name)")
        Button(role: .destructive) {
            isConfirming = true
        } label: {
            Text("Delete Now")
                // The Mac draws a borderless destructive button grey, as if it were off.
                .foregroundStyle(.red)
                .frame(minHeight: Self.minTapHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Delete Now, \(name)")
    }

    #if os(iOS)
    private static let minTapHeight: CGFloat = 44
    /// The bordered style adds 7 pt above and below its label.
    private static let minLabelHeight: CGFloat = 30
    #else
    private static let minTapHeight: CGFloat? = nil
    private static let minLabelHeight: CGFloat? = nil
    #endif

    /// The post's first words in quotes, or what it is when it has none.
    private var name: String {
        let words = post.text.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return post.photos.isEmpty ? "this post" : "this photo post" }
        let start = words.prefix(6).joined(separator: " ")
        let short = start.prefix(40)
        return "“\(short)\(words.count > 6 || short.count < start.count ? "…" : "")”"
    }
}
