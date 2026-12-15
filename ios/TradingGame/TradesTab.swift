import SwiftUI

/// Every trade, newest first, with the quote it used.
struct TradesTab: View {
    @EnvironmentObject var store: DataStore
    @State private var filter = "All"

    private var players: [String] {
        var names: [String] = store.game.standings.map(\.player)
        for t in store.game.trades where !names.contains(t.player) { names.append(t.player) }
        return names
    }

    private var waiting: [Standing] {
        store.game.standings.filter { s in
            !store.game.trades.contains { $0.player == s.player } && (filter == "All" || filter == s.player)
        }
    }

    private var shown: [Trade] {
        let all = store.game.tradesNewestFirst
        return filter == "All" ? all : all.filter { $0.player == filter }
    }

    static func day(_ t: Trade) -> String { String(t.decisionTime.prefix(10)) }

    /// The days that have trades, in the order the newest-first list shows them.
    private var days: [String] {
        var seen: [String] = []
        for t in shown where !seen.contains(Self.day(t)) { seen.append(Self.day(t)) }
        return seen
    }

    var body: some View {
        GamePage {
            SectionTitle("Trade log")
            Note("Every trade, newest first, logged when it was decided, with the quote it used.")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Chip(title: "All", selected: filter == "All") { filter = "All" }
                    ForEach(players, id: \.self) { name in
                        Chip(title: name, selected: filter == name) { filter = name }
                    }
                }
            }
            if shown.isEmpty && waiting.isEmpty {
                Text("No trades yet.")
                    .foregroundColor(Theme.muted)
                    .card()
            }
            // Grouped by day (Eastern time), newest day first, so today's trades stand out.
            ForEach(days, id: \.self) { day in
                DayHeader(day: day, count: shown.filter { Self.day($0) == day }.count)
                ForEach(shown.filter { Self.day($0) == day }) { t in
                    TradeRow(trade: t)
                }
            }
            // A player with no trades still gets a line, so everyone shows up here.
            ForEach(waiting) { s in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        PlayerDot(name: s.player, size: 8)
                        Text(s.player).foregroundColor(PlayerStyle.color(s.player))
                    }
                    .font(Theme.book(.caption))
                    Text("No trades yet." + (s.note.lowercased().contains("join") ? " " + s.note + "." : ""))
                        .font(Theme.book(.footnote))
                        .foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .card()
            }
        }
    }
}

/// "Today" or "Fri Dec 11" above each day's trades.
struct DayHeader: View {
    let day: String
    let count: Int

    private var isToday: Bool { day == Fmt.todayET() }

    var body: some View {
        HStack(spacing: 8) {
            Text(isToday ? "Today" : Fmt.weekdayDate(day))
                .font(Theme.serif(17))
                .foregroundColor(isToday ? Theme.gold : Theme.cream)
            Text("\(count) " + (count == 1 ? "trade" : "trades"))
                .font(Theme.book(.caption))
                .foregroundColor(Theme.muted)
            Rectangle()
                .fill(isToday ? Theme.goldTrim : Theme.line)
                .frame(height: 1)
        }
        .padding(.top, 6)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct TradeRow: View {
    let trade: Trade
    @State private var showQuote = false

    private var isToday: Bool { TradesTab.day(trade) == Fmt.todayET() }

    private var isSell: Bool { trade.action.lowercased() == "sell" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Tag(text: trade.action.uppercased(), color: isSell ? Theme.red : Theme.green)
                Text(headline)
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.cream)
                if !trade.ticker.isEmpty { ChartLink(ticker: trade.ticker) }
                Spacer(minLength: 6)
                Text(Fmt.money(trade.total))
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.text)
            }
            HStack(spacing: 6) {
                PlayerDot(name: trade.player, size: 8)
                Text(trade.player)
                    .foregroundColor(PlayerStyle.color(trade.player))
                Text("·").foregroundColor(Theme.muted)
                Text(time)
                    .foregroundColor(isToday ? Theme.gold : Theme.cream)
                if isToday {
                    Text("TODAY")
                        .font(Theme.book(.caption2, .bold))
                        .foregroundColor(Theme.ink)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Theme.gold))
                }
            }
            .font(Theme.book(.caption))
            Text(trade.company + " · cash left " + Fmt.money(trade.cashLeft))
                .font(Theme.book(.caption))
                .foregroundColor(Theme.muted)
            if !trade.notes.isEmpty {
                (Text("Why: ").bold() + Text(trade.notes))
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !trade.quote.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showQuote.toggle() }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: showQuote ? "chevron.down" : "chevron.right")
                            .font(.caption2.weight(.semibold))
                        Text("Quote: " + trade.quote)
                            .font(Theme.book(.caption))
                            .multilineTextAlignment(.leading)
                            .lineLimit(showQuote ? nil : 1)
                    }
                    .foregroundColor(Theme.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private var headline: String {
        if trade.action.lowercased() == "dividend" { return trade.ticker }
        return Fmt.shares(trade.shares) + " " + trade.ticker + " @ " + Fmt.money(trade.price)
    }

    private var time: String {
        Fmt.when(trade.decisionTime) + (trade.decisionTime.contains("T") ? " ET" : "")
    }
}
