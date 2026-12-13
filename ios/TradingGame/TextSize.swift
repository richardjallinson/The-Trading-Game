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

    private var chosenSize: DynamicTypeSize {
        switch textSize {
        case "s": return .medium
        case "l": return .xLarge
        case "xl": return .xxxLarge
        default: return .large
        }
    }

    func body(content: Content) -> some View {
        // Times New Roman by default, like the web page; text styles still scale with the size chosen.
        let styled = content.font(Theme.book(.body))
        if textSize == "sys" {
            styled
        } else {
            styled.dynamicTypeSize(chosenSize)
        }
    }
}

/// The Display card at the top of the Settings tab.
struct TextSizeCard: View {
    @AppStorage(DisplayPrefsKeys.textSize) private var textSize = "m"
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
                .font(Theme.book(.subheadline, .semibold))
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
                .font(Theme.book(.footnote))
                .foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Text("Open the app on")
                .font(Theme.book(.subheadline, .semibold))
                .foregroundColor(Theme.cream)
            Picker("Open the app on", selection: $openTab) {
                Text("Scores").tag("scoreboard")
                Text("Holdings").tag("holdings")
                Text("Trades").tag("trades")
                Text("Radar").tag("radar")
                Text("Records").tag("records")
            }
            .pickerStyle(.segmented)
            Button("Reset display settings") {
                textSize = "m"
                openTab = "scoreboard"
            }
            .font(Theme.book(.subheadline, .semibold))
            .frame(minHeight: 44, alignment: .leading)
        }
        .card()
    }
}
