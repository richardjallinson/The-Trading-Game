import SwiftUI

/// The app's own text size, so the app can be smaller (or larger) than the iPhone's setting.
enum TextSize: String, CaseIterable, Identifiable {
    case small, standard, large, iPhone

    var id: String { rawValue }

    var label: String {
        switch self {
        case .small: return "Small"
        case .standard: return "Standard"
        case .large: return "Large"
        case .iPhone: return "iPhone"
        }
    }

    /// nil means follow the iPhone's own Text Size setting.
    var dynamicType: DynamicTypeSize? {
        switch self {
        case .small: return .small
        case .standard: return .large
        case .large: return .xxLarge
        case .iPhone: return nil
        }
    }

    static let storageKey = "textSize"
}

/// Applies the chosen text size to everything under it.
struct AppTextSize: ViewModifier {
    @AppStorage(TextSize.storageKey) private var raw = TextSize.standard.rawValue

    func body(content: Content) -> some View {
        let size = TextSize(rawValue: raw) ?? .standard
        if let d = size.dynamicType {
            content.dynamicTypeSize(d)
        } else {
            content
        }
    }
}

/// The Text size card on the Rules tab.
struct TextSizeCard: View {
    @AppStorage(TextSize.storageKey) private var raw = TextSize.standard.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "textformat.size").foregroundColor(Theme.gold)
                Text("Text size")
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
            }
            Picker("Text size", selection: $raw) {
                ForEach(TextSize.allCases) { s in
                    Text(s.label).tag(s.rawValue)
                }
            }
            .pickerStyle(.segmented)
            Text("\"iPhone\" follows Settings > Display & Brightness > Text Size.")
                .font(.footnote)
                .foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}
