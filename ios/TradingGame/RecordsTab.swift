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

            if store.league == .regular {
                SectionTitle("Hall of Fame")
                HallOfFame(rounds: store.rounds, current: store.game.round) { openRound = $0 }
            }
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
    @State private var votes: [String: Int]?

    /// How many fans picked the winner in the in-app vote.
    private var fanLine: String? {
        guard let v = votes else { return nil }
        let total = v.values.reduce(0, +)
        guard total > 0 else { return nil }
        let right = v[round.winner] ?? 0
        let who = round.winner.replacingOccurrences(of: #"\s*\(.*\)\s*$"#, with: "", options: .regularExpression)
        return "🎯 \(right) of \(total) " + (total == 1 ? "fan" : "fans") + " picked " + who + " to win."
    }

    var body: some View {
        NavigationView {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let fans = fanLine {
                            Text(fans)
                                .font(Theme.book(.subheadline, .semibold))
                                .foregroundColor(Theme.gold)
                                .fixedSize(horizontal: false, vertical: true)
                        }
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
        .preferredColorScheme(Theme.colorScheme)
        .task {
            if votes == nil { votes = try? await Votes.counts(round: round.number) }
            if game == nil, !round.file.isEmpty {
                game = await GameFeed.fetchArchive(round.file)
                failed = game == nil
            }
        }
    }
}


// MARK: - Radar

/// What the bots are doing: shared stocks, best calls, watch lists and the most-traded names.
struct RadarTab: View {
    @EnvironmentObject var store: DataStore

    private var radar: Radar { store.game.radar }

    var body: some View {
        GamePage {
            SectionTitle("Radar")
            Note("What the bots are doing, not investment advice.")
            crowdCard
            callsCard
            watchCard
            hotCard
        }
    }

    // Crowd favourites: from the referee, or worked out from today's holdings.
    private var crowd: [Radar.Crowd] {
        if !radar.crowd.isEmpty { return radar.crowd }
        var holders: [String: [String]] = [:]
        var names: [String: String] = [:]
        for p in store.game.positions where (p.shares ?? 0) > 0 {
            if !(holders[p.ticker]?.contains(p.player) ?? false) { holders[p.ticker, default: []].append(p.player) }
            names[p.ticker] = p.name
        }
        return holders.filter { $0.value.count > 1 }
            .map { Radar.Crowd(ticker: $0.key, name: names[$0.key] ?? "", holders: $0.value, since: "", isNew: false) }
            .sorted { $0.holders.count == $1.holders.count ? $0.ticker < $1.ticker : $0.holders.count > $1.holders.count }
    }

    private var crowdCard: some View {
        RadarCard(title: "Crowd favourites", icon: "person.3.fill",
                  note: "Stocks that two or more bots own right now.") {
            if crowd.isEmpty {
                RadarEmpty(text: "No stock is shared yet. When two bots own the same one, it shows here.")
            }
            ForEach(crowd) { c in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(c.ticker).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                        ChartLink(ticker: c.ticker)
                        Text(c.name).font(Theme.book(.subheadline)).foregroundColor(Theme.muted).lineLimit(1)
                        if c.isNew { Tag(text: "NEW", color: Theme.amber) }
                        Spacer(minLength: 4)
                        Text("\(c.holders.count) " + (c.holders.contains(where: { PlayerStyle.isHuman($0) }) ? "players" : "bots")).font(Theme.book(.footnote, .semibold)).foregroundColor(Theme.goldTrim)
                    }
                    HStack(spacing: 6) {
                        ForEach(c.holders, id: \.self) { h in
                            PlayerAvatar(name: h, size: 24)
                            Text(h.shortPlayerName).font(Theme.book(.footnote)).foregroundColor(PlayerStyle.color(h))
                        }
                    }
                    if !c.since.isEmpty {
                        Text("Shared since " + Fmt.when(c.since, dateOnly: true)).font(Theme.book(.caption)).foregroundColor(Theme.muted)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    // Best calls: from the referee, or the top five buys worked out on the phone.
    private var calls: [Radar.Call] {
        if !radar.calls.isEmpty { return radar.calls }
        let top = RoundStats(store.game).allBuys.filter { $0.gain > 0.004 }.sorted { $0.pct > $1.pct }.prefix(5)
        return top.enumerated().map { i, r in
            Radar.Call(id: i, player: r.trade.player, ticker: r.trade.ticker, name: r.trade.company,
                       boughtAt: r.trade.price, now: r.allSold ? (r.soldShares > 0 ? r.soldValue / r.soldShares : nil) : r.latestPrice,
                       gain: r.gain, gainPct: r.pct, status: r.allSold ? "Sold" : "Open", why: r.trade.notes)
        }
    }

    private var callsCard: some View {
        RadarCard(title: "Best calls", icon: "star.fill", note: "The round's best trades so far, by percent gain.") {
            if calls.isEmpty { RadarEmpty(text: "No winning trades yet. The best calls appear once a trade is in the green.") }
            ForEach(calls) { c in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        PlayerAvatar(name: c.player, size: 24)
                        Text(c.player.shortPlayerName).font(Theme.book(.subheadline, .semibold)).foregroundColor(PlayerStyle.color(c.player))
                        Text(c.ticker).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                        ChartLink(ticker: c.ticker)
                        Spacer(minLength: 4)
                        if let g = c.gainPct {
                            Text(Fmt.pct(g)).font(Theme.book(.subheadline, .semibold)).foregroundColor(PlayerStyle.tone(g))
                        }
                    }
                    Text(callLine(c)).font(Theme.book(.footnote)).foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if !c.why.isEmpty {
                        (Text("Why: ").bold() + Text(c.why)).font(Theme.book(.footnote)).foregroundColor(Theme.text)
                            .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func callLine(_ c: Radar.Call) -> String {
        var s: String = "Bought at " + Fmt.money(c.boughtAt)
        let verb: String = c.status.lowercased() == "sold" ? ", sold at " : ", now "
        s += verb + Fmt.money(c.now)
        if let g = c.gain { s += " · " + Fmt.signedMoney(g) }
        return s + (c.status.lowercased() == "sold" ? " (sold)" : " (still held)")
    }

    private var watchCard: some View {
        RadarCard(title: "On the radar", icon: "scope", note: "Stocks each bot is watching but hasn't bought.") {
            if radar.watching.isEmpty {
                RadarEmpty(text: "Watch lists arrive Monday. Each bot will share up to five stocks it's eyeing, with a one-line reason.")
            }
            ForEach(radar.watching) { w in
                HStack(alignment: .top, spacing: 10) {
                    PlayerAvatar(name: w.player, size: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(w.ticker).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                            ChartLink(ticker: w.ticker)
                            Text(w.name).font(Theme.book(.footnote)).foregroundColor(Theme.muted).lineLimit(1)
                        }
                        Text(w.reason).font(Theme.book(.footnote)).foregroundColor(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(w.player.shortPlayerName + (w.asOf.isEmpty ? "" : " · " + Fmt.when(w.asOf) + " ET"))
                            .font(Theme.book(.caption)).foregroundColor(PlayerStyle.color(w.player))
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    // Hot this week: from the referee, or counted from this week's trades.
    private var hot: [Radar.Hot] {
        if !radar.hot.isEmpty { return radar.hot }
        var rows: [String: (name: String, buys: Int, sells: Int, players: [String])] = [:]
        for t in store.game.trades where ["buy", "sell"].contains(t.action.lowercased()) && !t.ticker.isEmpty {
            var r = rows[t.ticker] ?? (t.company, 0, 0, [])
            if t.action.lowercased() == "buy" { r.buys += 1 } else { r.sells += 1 }
            if !r.players.contains(t.player) { r.players.append(t.player) }
            rows[t.ticker] = r
        }
        let list: [Radar.Hot] = rows.map { k, v in
            Radar.Hot(ticker: k, name: v.name, trades: v.buys + v.sells, buys: v.buys, sells: v.sells, players: v.players)
        }
        return Array(list.sorted { $0.trades == $1.trades ? $0.ticker < $1.ticker : $0.trades > $1.trades }.prefix(5))
    }

    private var hotCard: some View {
        RadarCard(title: "Hot this week", icon: "flame.fill", note: "The most-traded stocks this week.") {
            if hot.isEmpty { RadarEmpty(text: "No trades yet this week.") }
            ForEach(hot) { h in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(h.ticker).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                    ChartLink(ticker: h.ticker)
                    Text(h.name).font(Theme.book(.footnote)).foregroundColor(Theme.muted).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(h.trades) " + (h.trades == 1 ? "trade" : "trades"))
                        .font(Theme.book(.footnote, .semibold)).foregroundColor(Theme.goldTrim)
                }
                Text(hotLine(h)).font(Theme.book(.caption)).foregroundColor(Theme.muted)
            }
        }
    }

    private func hotLine(_ h: Radar.Hot) -> String {
        let who: String = h.players.map(\.shortPlayerName).joined(separator: ", ")
        return "\(h.buys) bought, \(h.sells) sold" + (who.isEmpty ? "" : " · " + who)
    }
}

/// A Radar section card with a gold title, icon and short note.
struct RadarCard<Content: View>: View {
    let title: String
    let icon: String
    let note: String
    let content: Content

    init(title: String, icon: String, note: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.icon = icon; self.note = note; self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundColor(Theme.gold)
                Text(title).font(Theme.serif(19)).foregroundColor(Theme.gold)
            }
            Text(note).font(Theme.book(.footnote)).foregroundColor(Theme.muted)
            content
        }
        .card()
    }
}

/// Friendly placeholder for a Radar section with no data yet.
struct RadarEmpty: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.book(.subheadline))
            .foregroundColor(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)
    }
}
