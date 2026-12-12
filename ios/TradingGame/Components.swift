import SwiftUI

/// Gold section title in the serif face.
struct SectionTitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(Theme.serif(22))
            .foregroundColor(Theme.gold)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Rounded filter button; gold when selected.
struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.book(.subheadline, .semibold))
                .foregroundColor(selected ? Theme.ink : Theme.cream)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule().fill(selected ? Theme.goldTrim : Theme.panelTop))
                .overlay(Capsule().stroke(selected ? Theme.gold : Theme.goldDark, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Small rounded label.
struct Tag: View {
    let text: String
    var color: Color = Theme.muted

    var body: some View {
        Text(text)
            .font(Theme.book(.caption, .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
            .overlay(Capsule().stroke(color.opacity(0.55), lineWidth: 1))
    }
}

/// Small coloured dot for a player or the TSX.
struct PlayerDot: View {
    let name: String
    var isBenchmark = false
    var size: CGFloat = 10

    var body: some View {
        Circle()
            .fill(PlayerStyle.color(name, isBenchmark: isBenchmark))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Grey explanatory line under a section title.
struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(Theme.book(.footnote))
            .foregroundColor(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}
