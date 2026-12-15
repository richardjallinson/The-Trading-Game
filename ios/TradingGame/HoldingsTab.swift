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

/// Price now minus price paid, treated as 0 when they match to the cent (for the Paid colour).
private func paidChange(_ price: Double?, _ paid: Double) -> Double? {
    guard let price = price else { return nil }
    let diff: Double = price - paid
    return abs(diff) < 0.005 ? 0 : diff
}

struct HoldingsCard: View {
    let player: String
    let positions: [Position]
    let cash: Double?
    var note: String = ""

    // Same fonts and colours as the GitHub Pages Holdings table.
    private let row = Theme.serif(16, weight: .regular)
    private let rowBold = Theme.serif(16)
    private let small = Theme.serif(14, weight: .regular)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                PlayerDot(name: player)
                Text(player)
                    .font(Theme.serif(19))
                    .foregroundColor(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                (Text("Cash  ").font(row).foregroundColor(Theme.muted)
                 + Text(Fmt.money(cash)).font(rowBold).foregroundColor(Theme.text))
                    .lineLimit(1)
            }
            (Text("Portfolio total   ").font(row).foregroundColor(Theme.muted)
             + Text(Fmt.money(portfolioTotal)).font(rowBold).foregroundColor(Theme.cream))
            if let total = totalGain {
                (Text("Profit on stocks   ").font(row).foregroundColor(Theme.muted)
                 + Text((total > 0.004 ? "+" : "") + Fmt.money(total)).font(rowBold).foregroundColor(PlayerStyle.tone(total)))
            }
            if positions.isEmpty {
                Text("No stocks yet. All cash." + (note.lowercased().contains("join") ? " " + note + "." : ""))
                    .font(row)
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Grid(alignment: .topTrailing, horizontalSpacing: 8, verticalSpacing: 0) {
                    GridRow {
                        header("Stock")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .gridColumnAlignment(.leading)
                        header("Shares")
                        header("Price")
                        header("Value")
                    }
                    .padding(.bottom, 6)
                    Rectangle().fill(Theme.line).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                    ForEach(Array(positions.enumerated()), id: \.element.id) { i, p in
                        GridRow {
                            VStack(alignment: .leading, spacing: 2) {
                                // Ticker always on one line; the chart and quote buttons sit under the name.
                                Text(p.ticker).font(rowBold).foregroundColor(Theme.cream)
                                    .lineLimit(1)
                                    .fixedSize()
                                Text(p.name).font(small).foregroundColor(Theme.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 4) {
                                    ChartLink(ticker: p.ticker)
                                    QuoteLink(ticker: p.ticker)
                                }
                                .padding(.leading, -6)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .gridColumnAlignment(.leading)
                            Text(Fmt.shares(p.shares)).font(row).foregroundColor(Theme.text)
                            VStack(alignment: .trailing, spacing: 2) {
                                (Text("Now ").font(small).foregroundColor(Theme.muted)
                                 + Text(Fmt.money(p.price)).font(row).foregroundColor(Theme.text))
                                    .lineLimit(1)
                                    .fixedSize()
                                if let paid = p.paidPerShare {
                                    // Green when the price is now above what was paid, red when below, grey when equal.
                                    Text("Paid " + Fmt.money(paid)).font(small)
                                        .foregroundColor(PlayerStyle.tone(paidChange(p.price, paid)))
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                                if !p.quoteTime.isEmpty {
                                    Text(Fmt.when(p.quoteTime)).font(small).foregroundColor(Theme.muted)
                                        .multilineTextAlignment(.trailing)
                                    if QuoteKind.isStale(p.quoteTime) {
                                        Text("EARLIER QUOTE")
                                            .font(Theme.serif(11))
                                            .tracking(0.5)
                                            .foregroundColor(Theme.amber)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .overlay(Capsule().stroke(Theme.amber.opacity(0.7), lineWidth: 1))
                                    }
                                }
                            }
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(Fmt.money(p.value)).font(row).foregroundColor(Theme.text)
                                if let g = p.gain {
                                    Text("Gain " + (g > 0.004 ? "+" : "") + Fmt.money(g)).font(Theme.serif(14)).foregroundColor(PlayerStyle.tone(g))
                                }
                            }
                        }
                        .padding(.vertical, 10)
                        .accessibilityElement(children: .combine)
                        if i < positions.count - 1 {
                            Rectangle().fill(Theme.line.opacity(0.6)).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                        }
                    }
                }
            }
        }
        .card()
    }

    private func header(_ t: String) -> some View {
        Text(t).font(Theme.serif(14)).foregroundColor(Theme.goldTrim)
    }

    private var portfolioTotal: Double {
        let stocks: Double = positions.compactMap(\.value).reduce(0, +)
        return ((stocks + (cash ?? 0)) * 100).rounded() / 100
    }

    private var totalGain: Double? {
        let g = positions.compactMap(\.gain)
        return g.isEmpty ? nil : (g.reduce(0, +) * 100).rounded() / 100
    }
}
