import SwiftUI

/// What each player owns now, valued at the latest logged price.
struct HoldingsTab: View {
    @EnvironmentObject var store: DataStore

    /// Players in scoreboard order, then anyone else who holds shares.
    private var players: [String] {
        var names = store.game.standings.map(\.player)
        for p in store.game.positions where !names.contains(p.player) { names.append(p.player) }
        return names
    }

    var body: some View {
        GamePage {
            SectionTitle("What each player owns")
            Note("Shares held now, valued at the latest logged price.")
            ForEach(players, id: \.self) { name in
                HoldingsCard(
                    player: name,
                    positions: store.game.positions.filter { $0.player == name },
                    cash: store.game.standings.first { $0.player == name }?.cash,
                    note: store.game.standings.first { $0.player == name }?.note ?? ""
                )
            }
        }
    }
}

struct HoldingsCard: View {
    let player: String
    let positions: [Position]
    let cash: Double?
    var note: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                PlayerDot(name: player)
                Text(player)
                    .font(Theme.serif(20))
                    .foregroundColor(Theme.gold)
            }
            if let total = totalGain {
                (Text("Profit on stocks ").foregroundColor(Theme.muted)
                 + Text((total > 0.004 ? "+" : "") + Fmt.money(total)).bold().foregroundColor(PlayerStyle.tone(total)))
                    .font(Theme.book(.subheadline))
            }
            if positions.isEmpty {
                Text("No shares yet. All cash." + (note.lowercased().contains("join") ? " " + note + "." : ""))
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.muted)
            }
            ForEach(positions) { p in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(p.ticker)
                            .font(Theme.book(.subheadline, .semibold))
                            .foregroundColor(Theme.cream)
                        Text(p.name)
                            .font(Theme.book(.subheadline))
                            .foregroundColor(Theme.muted)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(Fmt.money(p.value))
                                .font(Theme.book(.subheadline, .semibold))
                                .foregroundColor(Theme.text)
                            if let g = p.gain {
                                Text((g > 0.004 ? "+" : "") + Fmt.money(g))
                                    .font(Theme.book(.caption, .semibold))
                                    .foregroundColor(PlayerStyle.tone(g))
                            }
                        }
                    }
                    Text(detail(p))
                        .font(Theme.book(.caption))
                        .foregroundColor(Theme.muted)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                Divider().background(Theme.line)
            }
            HStack {
                Text("Cash")
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.muted)
                Spacer()
                Text(Fmt.money(cash))
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.text)
            }
        }
        .card()
    }

    private var totalGain: Double? {
        let g = positions.compactMap(\.gain)
        return g.isEmpty ? nil : (g.reduce(0, +) * 100).rounded() / 100
    }

    private func detail(_ p: Position) -> String {
        var s = Fmt.shares(p.shares) + " shares at " + Fmt.money(p.price)
        if !p.quoteTime.isEmpty {
            if QuoteKind.isClose(p.quoteTime) {
                s += " · close " + Fmt.when(p.quoteTime, dateOnly: true)
            } else {
                s += " · earlier quote " + Fmt.when(p.quoteTime) + (p.quoteTime.contains("T") ? " ET" : "")
            }
        }
        return s
    }
}
