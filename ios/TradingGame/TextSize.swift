import SwiftUI

/// Display settings, the same choices as Prophecy Scanner: text size, font, and the tab the app opens on.
enum DisplayPrefsKeys {
    static let textSize = "textSize"     // sys, s, m, l, xl
    static let fontStyle = "fontStyle"   // sans, serif
    static let openTab = "openTab"       // scoreboard, holdings, trades, records
}

/// Applies the chosen text size and font to everything under it.
struct AppTextSize: ViewModifier {
    @AppStorage(DisplayPrefsKeys.textSize) private var textSize = "m"
    @AppStorage(DisplayPrefsKeys.fontStyle) private var fontStyle = "sans"

    private var chosenSize: DynamicTypeSize {
        switch textSize {
        case "s": return .medium
        case "l": return .xLarge
        case "xl": return .xxxLarge
        default: return .large
        }
    }

    func body(content: Content) -> some View {
        if textSize == "sys" {
            styled(content)
        } else {
            styled(content).dynamicTypeSize(chosenSize)
        }
    }

    @ViewBuilder
    private func styled(_ content: Content) -> some View {
        if #available(iOS 16.1, *) {
            // nil leaves each text its own design, so the serif titles stay serif on "Standard".
            content.fontDesign(fontStyle == "serif" ? .serif : nil)
        } else {
            content
        }
    }
}

/// The Display card at the top of the Settings tab.
struct TextSizeCard: View {
    @AppStorage(DisplayPrefsKeys.textSize) private var textSize = "m"
    @AppStorage(DisplayPrefsKeys.fontStyle) private var fontStyle = "sans"
    @AppStorage(DisplayPrefsKeys.openTab) private var openTab = "scoreboard"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "textformat.size").foregroundColor(Theme.gold)
                Text("Display")
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
            }
            Text("Text size")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.cream)
            Picker("Text size", selection: $textSize) {
                Text("iPhone").tag("sys")
                Text("Small").tag("s")
                Text("Normal").tag("m")
                Text("Large").tag("l")
                Text("XL").tag("xl")
            }
            .pickerStyle(.segmented)
            Text("\u{201C}iPhone\u{201D} follows the text size set in the iPhone\u{2019}s own Settings.")
                .font(.footnote)
                .foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Text("Font")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.cream)
            Picker("Font", selection: $fontStyle) {
                Text("Standard").tag("sans")
                Text("Serif (book style)").tag("serif")
            }
            .pickerStyle(.segmented)
            Text("Open the app on")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.cream)
            Picker("Open the app on", selection: $openTab) {
                Text("Scores").tag("scoreboard")
                Text("Holdings").tag("holdings")
                Text("Trades").tag("trades")
                Text("Records").tag("records")
            }
            .pickerStyle(.segmented)
            Button("Reset display settings") {
                textSize = "m"
                fontStyle = "sans"
                openTab = "scoreboard"
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44, alignment: .leading)
        }
        .card()
    }
}
