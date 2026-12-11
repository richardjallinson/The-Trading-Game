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
            if positions.isEmpty {
                Text("No shares yet. All cash." + (note.lowercased().contains("join") ? " " + note + "." : ""))
                    .font(.subheadline)
                    .foregroundColor(Theme.muted)
            }
            ForEach(positions) { p in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(p.ticker)
                            .font(.headline)
                            .foregroundColor(Theme.cream)
                        Text(p.name)
                            .font(.subheadline)
                            .foregroundColor(Theme.muted)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text(Fmt.money(p.value))
                            .font(.headline)
                            .foregroundColor(Theme.text)
                    }
                    Text(detail(p))
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                Divider().background(Theme.line)
            }
            HStack {
                Text("Cash")
                    .font(.subheadline)
                    .foregroundColor(Theme.muted)
                Spacer()
                Text(Fmt.money(cash))
                    .font(.headline)
                    .foregroundColor(Theme.text)
            }
        }
        .card()
    }

    private func detail(_ p: Position) -> String {
        var s = Fmt.shares(p.shares) + " shares at " + Fmt.money(p.price)
        if !p.quoteTime.isEmpty {
            s += " · quote " + Fmt.when(p.quoteTime) + (p.quoteTime.contains("T") ? " ET" : "")
        }
        return s
    }
}
