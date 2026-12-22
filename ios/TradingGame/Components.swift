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
        // Wall Street game: US tickers as they are (no .TO).
        // Class shares use a slash on StockCharts (BRK.B -> BRK/B).
        let us = League.current.isUS
            ? ticker.trimmingCharacters(in: .whitespaces).uppercased().replacingOccurrences(of: ".", with: "/") : nil
        guard let s = us ?? symbol(ticker),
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
        if League.current.isUS {
            // US stocks aren't on TMX Money: use Yahoo Finance's quote page.
            let t = ticker.trimmingCharacters(in: .whitespaces).uppercased().replacingOccurrences(of: ".", with: "-")
            guard !t.isEmpty, let q = t.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-"))) else { return nil }
            return URL(string: "https://finance.yahoo.com/quote/" + q)
        }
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
            .accessibilityLabel("Live quote for " + ticker + (League.current.isUS ? " on Yahoo Finance" : " on TMX Money"))
        }
    }
}


// MARK: - Index ticker

/// Keeps the latest index levels for the ticker strip (refreshed with the scores).
@MainActor
final class IndexFeed: ObservableObject {
    static let shared = IndexFeed()
    @Published var indices: [IndexQuote] = []
    /// US row for Bots vs. Wall Street: S&P 500, Dow, Nasdaq, ... (data/indices.json "us").
    @Published var us: [IndexQuote] = []
    private var loading = false

    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        guard let data = await GameFeed.fetchIndicesData() else { return }
        if let list = IndexQuote.parse(data), !list.isEmpty { indices = list }
        if let list = IndexQuote.parse(data, key: "us") { us = list }
        // NYSE holidays and early closes from "us_market", on top of the built-in list.
        if let root = J.object(data), let m = root["us_market"] as? JSONDict {
            let hol = J.dicts(m["Holidays"]).map { String(J.text($0["Date"]).prefix(10)) }.filter { !$0.isEmpty }
            let early = J.dicts(m["Early closes"]).map { String(J.text($0["Date"]).prefix(10)) }.filter { !$0.isEmpty }
            USCalendar.extraHolidays = Set(hol)
            USCalendar.extraEarlyCloses = Set(early)
        }
    }

    /// The row to show: the US one on Wall Street (Canadian row until the US one is published).
    func row(us wantUS: Bool) -> [IndexQuote] {
        wantUS && !us.isEmpty ? us : indices
    }
}

/// The ticker: S&P/TSX, TSX 60, Dow and S&P 500 with level and today's change. Tap one for its chart.
struct IndexTicker: View {
    @ObservedObject private var feed = IndexFeed.shared
    /// Wall Street: NYSE status line and the US row (S&P 500, Dow, Nasdaq first).
    var us = false

    var body: some View {
        let rows = feed.row(us: us)
        Group {
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    TimelineView(.periodic(from: .now, by: 30)) { ctx in
                        MarketStatusLine(now: ctx.date, us: us)
                    }
                    // One slim row that slides sideways (person's ask, Dec 18).
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { i, q in
                                if i > 0 {
                                    Rectangle().fill(Theme.line).frame(width: 1, height: 22)
                                }
                                cell(q)
                            }
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 2)
                    }
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.inset))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.goldTrim, lineWidth: 1))
                    if let t = rows.first?.asOf, !t.isEmpty {
                        Text("Delayed · " + Fmt.when(t) + " ET · slide for more")
                            .font(Theme.serif(11, weight: .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundColor(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
        .task { if feed.indices.isEmpty { await feed.load() } }
    }

    private func level(_ v: Double?) -> String {
        guard let v else { return "—" }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        let digits = v >= 10000 ? 0 : (v < 5 ? 4 : 2)
        f.maximumFractionDigits = digits
        f.minimumFractionDigits = digits
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }

    /// Today's change in points, e.g. "▲ 288.99", with as many decimals as the level shows.
    private func points(_ q: IndexQuote) -> String {
        guard let c = q.change else { return "—" }
        let lvl = q.price ?? 0
        let digits = lvl >= 10000 ? 0 : (lvl < 5 ? 4 : 2)
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.maximumFractionDigits = digits
        f.minimumFractionDigits = digits
        let body = f.string(from: NSNumber(value: abs(c))) ?? String(abs(c))
        let zero = abs(c) < (digits == 4 ? 0.00005 : 0.005)
        return (zero ? "" : (c > 0 ? "▲ " : "▼ ")) + body
    }

    @ViewBuilder
    private func cell(_ q: IndexQuote) -> some View {
        let c = q.change ?? 0
        let tone: Color = q.change == nil ? Theme.muted : (c > 0 ? Theme.green : c < 0 ? Theme.red : Theme.muted)
        let inner = HStack(alignment: .firstTextBaseline, spacing: 5) {
            // Fixed sizes so about three fit across an iPhone even with large text.
            Text(q.label)
                .font(Theme.serif(11, weight: .semibold))
                .foregroundColor(Theme.gold)
            Text(level(q.price))
                .font(Theme.serif(13))
                .foregroundColor(Theme.cream)
            Text(points(q))
                .font(Theme.serif(11, weight: .semibold))
                .foregroundColor(tone)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 7)
        if let url = q.chartURL {
            Link(destination: url) { inner }
                .accessibilityLabel(q.name + " " + level(q.price) + ", " + (q.change.map { String(format: "%+.2f points", $0) } ?? ""))
                .accessibilityHint("Opens the chart")
        } else {
            inner
        }
    }
}

/// "● Open · closes in 2h 14m" or "● Closed · opens Mon 9:30 AM", with the next bot scan on the right.
/// Worked out on the phone from TSX hours (9:30 AM-4 PM ET, 1 PM on early-close days) and the holiday list.
struct MarketStatusLine: View {
    let now: Date
    /// Wall Street: NYSE hours and the US holiday list instead of the TSX's.
    var us = false

    private func isTrading(_ day: String) -> Bool { us ? USCalendar.isTradingDay(day) : TSXCalendar.isTradingDay(day) }
    private func nextTrading(after day: String) -> String { us ? USCalendar.nextTradingDay(after: day) : TSXCalendar.nextTradingDay(after: day) }
    private func isEarly(_ day: String) -> Bool { us ? USCalendar.earlyCloses.contains(day) : TSXCalendar.earlyCloses.contains(day) }

    private static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Toronto")!
        return c
    }()

    private struct Status { let open: Bool; let text: String; let scan: String }

    private static func clock(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        return "\(h % 12 == 0 ? 12 : h % 12):" + String(format: "%02d", m) + (h >= 12 ? " PM" : " AM")
    }

    private static func dayLabel(_ day: String, today: String, next: String) -> String {
        if day == today { return "" }
        if day == next, let d = Fmt.day(day),
           cal.dateComponents([.day], from: Fmt.day(today) ?? d, to: d).day == 1 { return "tomorrow " }
        guard let d = Fmt.day(day) else { return "" }
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        return names[cal.component(.weekday, from: d) - 1] + " "
    }

    private var status: Status {
        let today = Fmt.dayString(now)
        let c = Self.cal.dateComponents([.hour, .minute], from: now)
        let mins = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let openAt = 9 * 60 + 30
        let trading = isTrading(today)
        let early = isEarly(today)
        let closeAt = early ? 13 * 60 : 16 * 60
        let lastScan = early ? 12 * 60 + 45 : 15 * 60 + 45
        // Next scan at :45, 9:45 AM to the last scan of the day.
        func firstScan(onOrAfter m: Int) -> Int? {
            var s = max(9 * 60 + 45, m)
            if s % 60 > 45 { s = (s / 60 + 1) * 60 + 45 } else { s = (s / 60) * 60 + 45 }
            return s <= lastScan ? s : nil
        }
        let nextDay = nextTrading(after: today)
        if trading && mins >= openAt && mins < closeAt {
            let left = closeAt - mins
            let scan = firstScan(onOrAfter: mins).map { "Next scan " + Self.clock($0) }
                ?? "Next scan " + Self.dayLabel(nextDay, today: today, next: nextDay) + "9:45 AM"
            return Status(open: true, text: "Open · closes in " + (left >= 60 ? "\(left / 60)h \(left % 60)m" : "\(left)m"), scan: scan)
        }
        let openDay = (trading && mins < openAt) ? today : nextDay
        let label = Self.dayLabel(openDay, today: today, next: nextDay)
        let scanDay = (trading && mins < lastScan) ? today : nextDay
        let scanToday = trading && mins < lastScan
        let scanAt = scanToday ? (firstScan(onOrAfter: mins) ?? 9 * 60 + 45) : 9 * 60 + 45
        return Status(open: false, text: "Closed · opens " + label + "9:30 AM",
                      scan: "Next scan " + Self.dayLabel(scanDay, today: today, next: nextDay) + Self.clock(scanAt))
    }

    var body: some View {
        let s = status
        HStack(spacing: 6) {
            Circle().fill(s.open ? Theme.green : Theme.muted).frame(width: 7, height: 7)
            Text((us ? "NYSE " : "TSX ") + s.text)
                .font(Theme.book(.caption, .semibold))
                .foregroundColor(s.open ? Theme.cream : Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 6)
            Text(s.scan)
                .font(Theme.book(.caption))
                .foregroundColor(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }
}
