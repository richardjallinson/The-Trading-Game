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
            ForEach(shown) { t in
                TradeRow(trade: t)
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

struct TradeRow: View {
    let trade: Trade
    @State private var showQuote = false

    private var isSell: Bool { trade.action.lowercased() == "sell" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Tag(text: trade.action.uppercased(), color: isSell ? Theme.red : Theme.green)
                Text(headline)
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.cream)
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
                    .foregroundColor(Theme.muted)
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
