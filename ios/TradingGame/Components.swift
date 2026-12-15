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

/// StockCharts.com links for TSX tickers. It's only a link to their public chart page;
/// nothing from StockCharts is copied or shown inside the app.
enum StockCharts {
    /// "SHOP" → SHOP.TO, "CCL.B" → CCL/B.TO (class shares), "SGML.V" stays SGML.V (TSX Venture).
    static func symbol(_ raw: String) -> String? {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        for prefix in ["TSX:", "TSXV:", "TSE:"] where t.hasPrefix(prefix) { t = String(t.dropFirst(prefix.count)) }
        guard !t.isEmpty, t.range(of: " ") == nil else { return nil }
        if t.hasSuffix(".TO") || t.hasSuffix(".V") { return t }
        if t.hasSuffix(".VN") { return String(t.dropLast(3)) + ".V" }
        if t.hasSuffix(":V") { return String(t.dropLast(2)) + ".V" }
        return t.replacingOccurrences(of: ".", with: "/") + ".TO"
    }

    static func url(_ ticker: String) -> URL? {
        guard let s = symbol(ticker),
              let q = s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        // Daily bars over 3 months (p=D, yr=0, mn=3, dy=0, as in StockCharts' own links).
        // Chart type and size can't be set by link: StockCharts remembers the last ones used in Safari.
        return URL(string: "https://stockcharts.com/sc3/ui/?s=" + q + "&p=D&yr=0&mn=3&dy=0")
    }
}

/// A small chart button beside a ticker. Opens the stock's chart on StockCharts.com in Safari.
struct ChartLink: View {
    let ticker: String

    var body: some View {
        if let url = StockCharts.url(ticker) {
            Link(destination: url) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(Theme.link)
                    .frame(minWidth: 30, minHeight: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Chart for " + ticker + " on StockCharts")
        }
    }
}

/// TMX Money (the TSX's own site) quote pages. Only a link; nothing from TMX is shown in the app.
enum TMXMoney {
    /// "SHOP" / "SHOP.TO" → SHOP, "SGML.V" → SGML (Venture), "CCL.B" stays CCL.B (class shares).
    static func symbol(_ raw: String) -> String? {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        for prefix in ["TSX:", "TSXV:", "TSE:"] where t.hasPrefix(prefix) { t = String(t.dropFirst(prefix.count)) }
        for suffix in [".TO", ".VN", ".V", ":V"] where t.hasSuffix(suffix) { t = String(t.dropLast(suffix.count)); break }
        guard !t.isEmpty, t.range(of: " ") == nil else { return nil }
        return t
    }

    static func url(_ ticker: String) -> URL? {
        guard let s = symbol(ticker),
              let q = s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        return URL(string: "https://money.tmx.com/en/quote/" + q)
    }
}

/// A small quote button beside a ticker. Opens the stock's live quote on TMX Money in Safari.
struct QuoteLink: View {
    let ticker: String

    var body: some View {
        if let url = TMXMoney.url(ticker) {
            Link(destination: url) {
                Image(systemName: "dollarsign.circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(Theme.link)
                    .frame(minWidth: 28, minHeight: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Live quote for " + ticker + " on TMX Money")
        }
    }
}
