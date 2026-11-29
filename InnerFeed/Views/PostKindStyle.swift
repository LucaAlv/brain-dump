import SwiftUI

extension PostKind: Identifiable {
    var id: String { rawValue }

    /// The types a person can pick; `untyped` is what you get by picking none.
    static let pickable: [PostKind] = [.idea, .learning, .quote]

    var label: String {
        switch self {
        case .untyped: "No type"
        case .idea: "Idea"
        case .learning: "Learning"
        case .quote: "Quote"
        }
    }

    var symbol: String {
        switch self {
        case .untyped: "circle.dashed"
        case .idea: "lightbulb"
        case .learning: "brain.head.profile"
        case .quote: "quote.opening"
        }
    }

    var tint: Color {
        switch self {
        case .untyped: .secondary
        case .idea: .orange
        case .learning: .accentColor
        case .quote: .teal
        }
    }
}

/// One row of type chips. Tapping the selected chip again clears the type.
struct KindChips: View {
    @Binding var kind: PostKind

    var body: some View {
        HStack(spacing: 8) {
            ForEach(PostKind.pickable) { option in
                let selected = option == kind
                Button {
                    kind = selected ? .untyped : option
                } label: {
                    Label(option.label, systemImage: option.symbol)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .foregroundStyle(selected ? Color.white : option.tint)
                        .background(selected ? option.tint : option.tint.opacity(0.12), in: .capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
