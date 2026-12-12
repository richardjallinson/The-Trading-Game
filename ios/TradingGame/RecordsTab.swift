import SwiftUI

/// Bragging rights for this round, and the Hall of Fame of finished rounds.
struct RecordsTab: View {
    @EnvironmentObject var store: DataStore
    @State private var openRound: PastRound?

    var body: some View {
        GamePage {
            SectionTitle("Bragging rights")
            Note(store.game.round.name + " so far. Trades are valued at the latest logged price; daily moves use each day's close.")
            StatsCards(game: store.game)

            SectionTitle("Hall of Fame")
            HallOfFame(rounds: store.rounds, current: store.game.round) { openRound = $0 }
        }
        .sheet(item: $openRound) { r in
            PastRoundSheet(round: r)
        }
    }
}

/// The stat cards. Also used for a finished round.
struct StatsCards: View {
    let game: GameData

    var body: some View {
        let s = RoundStats(game)
        VStack(spacing: 12) {
            if s.bestBuy == nil && s.biggestJump == nil && s.leadDaysCounted == 0 {
                Text("Records appear after the first trades and the first close.")
                    .foregroundColor(Theme.muted)
                    .card()
            }
            if let b = s.bestBuy {
                tradeCard(title: "Best trade", icon: "star.fill", result: b)
            }
            if let w = s.worstBuy {
                tradeCard(title: "Worst trade", icon: "hand.thumbsdown.fill", result: w)
            }
            if s.leadDaysCounted > 0 {
                leadCard(s)
            }
            if let j = s.biggestJump {
                moveCard(title: "Biggest one-day jump", icon: "arrow.up.right", move: j)
            }
            if let d = s.biggestDrop {
                moveCard(title: "Biggest one-day drop", icon: "arrow.down.right", move: d)
            }
            if let m = s.mostTrades {
                statCard(title: "Busiest trader", icon: "arrow.left.arrow.right", player: m.player,
                         big: "\(m.count) " + (m.count == 1 ? "trade" : "trades"), detail: nil, tone: nil)
            }
        }
    }

    private func tradeCard(title: String, icon: String, result r: RoundStats.TradeResult) -> some View {
        let t = r.trade
        var detail: String = "Bought " + Fmt.shares(t.shares) + " " + t.ticker + " at " + Fmt.money(t.price)
            + " on " + Fmt.when(t.decisionTime, dateOnly: true) + "."
        if r.soldShares > 0.0001 {
            let avg = r.soldValue / r.soldShares
            let lead: String = r.allSold ? " Sold all at " : " Sold " + Fmt.shares(r.soldShares) + " at "
            detail += lead + Fmt.money(avg) + ": " + Fmt.signedMoney(r.realized) + " locked in."
        }
        if !r.allSold {
            detail += " Still holding " + Fmt.shares(r.heldShares) + ", now " + Fmt.money(r.latestPrice)
                + ": " + Fmt.signedMoney(r.unrealized) + " on paper."
        }
        return statCard(title: title, icon: icon, player: t.player,
                        big: (r.gain > 0.004 ? "+" : "") + Fmt.money(r.gain), detail: detail, tone: r.gain)
    }

    private func moveCard(title: String, icon: String, move m: RoundStats.DayMove) -> some View {
        let dollars = m.change * 10_000
        return statCard(title: title, icon: icon, player: m.player,
                        big: Fmt.points(m.change),
                        detail: "On " + Fmt.weekdayDate(m.date) + ", about " + (dollars > 0 ? "+" : "") + Fmt.money(dollars) + " in one day.",
                        tone: m.change)
    }

    private func statCard(title: String, icon: String, player: String, big: String, detail: String?, tone: Double?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon).foregroundColor(Theme.gold)
                Text(title.uppercased())
                    .font(Theme.book(.caption, .heavy))
                    .tracking(1.5)
                    .foregroundColor(Theme.goldTrim)
            }
            HStack(alignment: .firstTextBaseline) {
                PlayerDot(name: player)
                Text(player)
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(PlayerStyle.color(player))
                Spacer(minLength: 6)
                Text(big)
                    .font(Theme.serif(22))
                    .foregroundColor(tone.map { PlayerStyle.tone($0) } ?? Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            if let detail {
                Text(detail)
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func leadCard(_ s: RoundStats) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "crown.fill").foregroundColor(Theme.gold)
                Text("DAYS IN THE LEAD")
                    .font(Theme.book(.caption, .heavy))
                    .tracking(1.5)
                    .foregroundColor(Theme.goldTrim)
            }
            ForEach(s.daysInLead, id: \.player) { row in
                HStack {
                    PlayerDot(name: row.player)
                    Text(row.player).foregroundColor(Theme.cream)
                    Spacer()
                    Text("\(row.days) of \(s.leadDaysCounted)")
                        .bold()
                        .foregroundColor(row.days > 0 ? Theme.text : Theme.muted)
                }
                .font(Theme.book(.subheadline))
            }
            Note("Counted at each day's close. A tied day counts for nobody.")
        }
        .card()
    }
}

/// Past winners, titles per bot, and when the next round starts.
struct HallOfFame: View {
    let rounds: RoundsFile
    let current: RoundInfo
    let open: (PastRound) -> Void

    private var next: RoundInfo { RoundInfo.computed(current.number + 1) }

    var body: some View {
        VStack(spacing: 12) {
            if !rounds.titles.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Titles")
                        .font(Theme.serif(18))
                        .foregroundColor(Theme.gold)
                    ForEach(rounds.titles, id: \.player) { t in
                        HStack {
                            PlayerDot(name: t.player)
                            Text(t.player).foregroundColor(Theme.cream)
                            Spacer()
                            Text(String(repeating: "🏆", count: min(t.wins, 6)) + (t.wins > 6 ? " \(t.wins)" : ""))
                                .accessibilityLabel("\(t.wins) " + (t.wins == 1 ? "title" : "titles"))
                        }
                        .font(Theme.book(.subheadline))
                    }
                }
                .card(border: Theme.gold, lineWidth: 2)
            }

            ForEach(rounds.past) { r in
                Button { open(r) } label: { pastRow(r) }
                    .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(current.name + " · " + current.dayLine)
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.cream)
                Text(current.dateRange + ". The winner joins the Hall of Fame.")
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(next.name + " starts " + Fmt.weekdayDate(next.start) + " and runs to " + Fmt.weekdayDate(next.end) + ", " + String(next.end.prefix(4)) + ".")
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.muted)
                if !rounds.note.isEmpty {
                    Text(rounds.note)
                        .font(Theme.book(.footnote))
                        .foregroundColor(Theme.goldTrim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .card()
        }
    }

    private func pastRow(_ r: PastRound) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(r.name)
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
                Spacer()
                Text(Fmt.when(r.start, dateOnly: true) + " to " + Fmt.when(r.end, dateOnly: true))
                    .font(Theme.book(.caption))
                    .foregroundColor(Theme.muted)
            }
            HStack(spacing: 6) {
                Text("🏆")
                Text(r.winner)
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(PlayerStyle.color(r.winner))
                Spacer()
                if let w = r.final.first {
                    Text(Fmt.pct(w.returnPct)).bold().foregroundColor(PlayerStyle.tone(w.returnPct))
                }
            }
            ForEach(r.final.dropFirst()) { s in
                HStack {
                    Text("#\(s.rank)").foregroundColor(Theme.goldTrim)
                    Text(s.player).foregroundColor(Theme.cream)
                    Spacer()
                    Text(Fmt.pct(s.returnPct)).foregroundColor(PlayerStyle.tone(s.returnPct))
                }
                .font(Theme.book(.subheadline))
            }
            if let b = r.benchmarkReturn {
                Text("TSX " + Fmt.pct(b))
                    .font(Theme.book(.caption))
                    .foregroundColor(Theme.muted)
            }
            if !r.file.isEmpty {
                Text("Tap for the round's records")
                    .font(Theme.book(.caption, .semibold))
                    .foregroundColor(Theme.goldTrim)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// A finished round's final standings and records.
struct PastRoundSheet: View {
    let round: PastRound
    @Environment(\.dismiss) private var dismiss
    @State private var game: GameData?
    @State private var failed = false

    var body: some View {
        NavigationView {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let game {
                            ForEach(game.standings) { s in
                                PlayerCard(standing: s, isLeader: s.player == round.winner, quote: game.latestQuote(s.player))
                            }
                            SectionTitle("Records")
                            StatsCards(game: game)
                        } else if failed || round.file.isEmpty {
                            ForEach(round.final) { s in
                                PlayerCard(standing: s, isLeader: s.player == round.winner)
                            }
                        } else {
                            ProgressView().frame(maxWidth: .infinity).padding(40)
                        }
                    }
                    .padding(16)
                    .readable()
                }
            }
            .navigationTitle(round.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            if game == nil, !round.file.isEmpty {
                game = await GameFeed.fetchArchive(round.file)
                failed = game == nil
            }
        }
    }
}
