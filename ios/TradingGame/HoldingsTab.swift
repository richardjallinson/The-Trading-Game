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
            MyHoldingsBlock()
            ForEach(players, id: \.self) { name in
                HoldingsCard(
                    player: name,
                    positions: store.game.positions.filter { $0.player == name },
                    cash: store.game.standings.first { $0.player == name }?.cash,
                    note: store.game.standings.first { $0.player == name }?.note ?? "",
                    trades: store.game.trades.filter { $0.player == name }
                )
            }
        }
    }
}

/// When the shares held now were bought: the buys since the player last held none of this stock.
/// Returns (first buy, last buy, number of buys), times as in the data (Eastern).
func purchaseTimes(_ trades: [Trade], ticker: String) -> (first: String, last: String, count: Int)? {
    func norm(_ s: String) -> String {
        var t = s.uppercased()
        for suf in [".TO", ":V", ".V"] where t.hasSuffix(suf) { t = String(t.dropLast(suf.count)) }
        return t
    }
    let key = norm(ticker)
    let mine = trades.filter { norm($0.ticker) == key }
        .sorted { $0.decisionTime == $1.decisionTime ? $0.id < $1.id : $0.decisionTime < $1.decisionTime }
    var held = 0.0
    var buys: [String] = []
    for t in mine {
        let a = t.action.lowercased()
        if a == "buy" {
            if held <= 0.0001 { buys = [] }
            held += t.shares ?? 0
            buys.append(t.decisionTime)
        } else if a == "sell" {
            held -= t.shares ?? 0
            if held <= 0.0001 { held = 0; buys = [] }
        }
    }
    guard let f = buys.first, let l = buys.last else { return nil }
    return (f, l, buys.count)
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
    /// This player's trades, used to show when each holding was bought.
    var trades: [Trade] = []
    /// Holdings tapped open to show today's high and low.
    @State private var open: Set<String> = []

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
                                if let b = purchaseTimes(trades, ticker: p.ticker) {
                                    // When the shares were bought (person's ask, Dec 17).
                                    Text("Bought " + Fmt.when(b.first) + (Fmt.when(b.first).contains(":") ? " ET" : ""))
                                        .font(small).foregroundColor(Theme.cream)
                                        .multilineTextAlignment(.trailing)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if b.count > 1 {
                                        Text("Last buy " + Fmt.when(b.last) + (Fmt.when(b.last).contains(":") ? " ET" : "") + " (\(b.count) buys)")
                                            .font(small).foregroundColor(Theme.cream)
                                            .multilineTextAlignment(.trailing)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
 if open.contains(p.id) {
                                    if let lo = p.dayLow, let hi = p.dayHigh {
                                        Text("Day " + Fmt.money(lo) + " – " + Fmt.money(hi))
                                            .font(small).foregroundColor(Theme.cream)
                                            .lineLimit(1).fixedSize()
                                    } else {
                                        Text("Day range not in yet").font(small).foregroundColor(Theme.muted)
                                    }
                                }
                                if !p.quoteTime.isEmpty {
                                    Text("Price at " + Fmt.when(p.quoteTime)).font(small).foregroundColor(Theme.muted)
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
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if open.contains(p.id) { open.remove(p.id) } else { open.insert(p.id) }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityHint("Tap to show today's high and low")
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
