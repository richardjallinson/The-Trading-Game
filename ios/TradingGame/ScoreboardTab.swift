import SwiftUI
import Charts
import CloudKit

/// Standings, the TSX benchmark and the race chart.
struct ScoreboardTab: View {
    @EnvironmentObject var store: DataStore
    /// The player whose own page is open (tap a card).
    @State private var openPlayer: Standing?
    /// The gold border follows the player last tapped (the leader until then); the leader has a crown.
    @AppStorage("lastTappedPlayer") private var lastTapped = ""
    @AppStorage("seenPlayerTip") private var seenTip = false

    private func highlighted(_ i: Int, _ s: Standing) -> Bool {
        let names = store.game.standings.map(\.player)
        if !lastTapped.isEmpty && names.contains(lastTapped) { return s.player == lastTapped }
        return isLeader(i)
    }

    var body: some View {
        // Website order: picture, title, The Trading Game, game switch, ticker, then the rest.
        GamePage(showsLeague: false) {
            HeaderView(part: .top)
            LeagueBlock()
            IndexTicker(us: store.league.isUS)
            HeaderView(part: .bottom)
            JoinGameLink()
            MyScoreBlock()
            LedeView(game: store.game)
            if store.game.standings.isEmpty {
                Text(store.hasLoadedOnce ? "No scores yet." : "Loading the scores…")
                    .foregroundColor(Theme.muted)
                    .card()
            }
            if !seenTip && !store.game.standings.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "hand.tap.fill").foregroundColor(Theme.gold)
                    Text("Tip: tap a player to see their page.")
                        .font(Theme.book(.subheadline, .semibold))
                        .foregroundColor(Theme.cream)
                    Spacer(minLength: 4)
                    Button { seenTip = true } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(Theme.muted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss tip")
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.inset))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.goldTrim, lineWidth: 1))
            }
            ForEach(Array(store.game.standings.enumerated()), id: \.element.id) { i, s in
                PlayerCard(standing: s, isLeader: isLeader(i), quote: store.game.latestQuote(s.player), tappable: true,
                           highlight: highlighted(i, s), crown: isLeader(i))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        lastTapped = s.player
                        seenTip = true
                        openPlayer = s
                    }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Opens " + s.player + "'s own page")
            }
            if let b = store.game.benchmark {
                BenchmarkCard(benchmark: b)
            }
            if let b2 = store.game.benchmark2 {
                HoldBenchmarkCard(benchmark: b2)
            }
            OilNewsLink()
            InPlayCard(positions: store.game.positions, players: store.game.standings.map(\.player))
            PriceStatus(game: store.game)
            TrashTalkCard(game: store.game)
            LateStartNote(standings: store.game.standings)
            ShareStandingsButton(game: store.game)
            RaceCard(points: store.game.race, players: store.game.standings.map(\.player), baseDate: store.game.round.baseDate)
            if store.league == .regular {
                PicksCard(players: store.game.standings.map(\.player), picks: store.game.latestPicks, round: store.game.round, tally: store.game.votes)
            }
            TrustFooter()
        }
        .sheet(item: $openPlayer) { s in
            PlayerPage(standing: s)
                .environmentObject(store)
        }
    }

    /// The top card is gold-edged only when it is ahead on its own.
    private func isLeader(_ i: Int) -> Bool {
        let rows = store.game.standings
        guard i == 0, rows.count > 1 else { return false }
        return rows[0].totalValue != rows[1].totalValue
    }
}

/// "Claude (AI) leads with $10,120.00 (+1.20%). The TSX is −0.20% since the Dec 10 close."
struct LedeView: View {
    let game: GameData

    var body: some View {
        if let top = game.standings.first {
            fullText(top)
                .font(Theme.book(.subheadline))
                .foregroundColor(Theme.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func fullText(_ top: Standing) -> Text {
        guard let b = game.benchmark else { return leadText(top) }
        return leadText(top)
            + Text(" The " + League.current.indexShort + " is ")
            + Text(Fmt.pct(b.returnPct)).bold().foregroundColor(PlayerStyle.tone(b.returnPct))
            + Text(" since the " + Fmt.when(game.round.baseDate, dateOnly: true) + " close.")
    }

    private func leadText(_ top: Standing) -> Text {
        let tied = game.standings.filter { $0.totalValue == top.totalValue }
        let amount = Text(Fmt.money(top.totalValue)).bold()
            + Text(" (")
            + Text(Fmt.pct(top.returnPct)).foregroundColor(PlayerStyle.tone(top.returnPct))
            + Text(").")
        if tied.count > 1 {
            let who = tied.count == game.standings.count
                ? "Everyone is even at "
                : tied.map(\.player).joined(separator: " and ") + " are tied at "
            return Text(who) + amount
        }
        return Text(top.player).bold().foregroundColor(PlayerStyle.color(top.player)) + Text(" leads with ") + amount
    }
}

/// One player's score card.
struct PlayerCard: View {
    let standing: Standing
    let isLeader: Bool
    var quote: Quote? = nil
    /// On the Scoreboard a card opens the player's own page ("View profile" line at the bottom).
    var tappable = false
    /// Gold border; nil means the leader gets it (Hall of Fame, player page).
    var highlight: Bool? = nil
    /// Small gold crown by the leader's name (Scoreboard).
    var crown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                PlayerAvatar(name: standing.player)
                Text(standing.player)
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.cream)
                if crown {
                    Image(systemName: "crown.fill")
                        .font(.caption)
                        .foregroundColor(Theme.gold)
                        .accessibilityLabel("Leader")
                }
                Spacer()
                Text("#\(standing.rank)")
                    .font(Theme.serif(16))
                    .foregroundColor(Theme.goldTrim)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.money(standing.totalValue))
                    .font(Theme.serif(30))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                if let g = gain {
                    Text((g > 0.004 ? "+" : "") + Fmt.money(g))
                        .font(Theme.serif(20))
                        .foregroundColor(PlayerStyle.tone(g))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            HStack(spacing: 10) {
                Text(Fmt.pct(standing.returnPct))
                    .bold()
                    .foregroundColor(PlayerStyle.tone(standing.returnPct))
                vsLine
            }
            .font(Theme.book(.subheadline))
            if let t = standing.today {
                (Text((t > 0.004 ? "+" : "") + Fmt.money(t)).bold().foregroundColor(PlayerStyle.tone(t))
                    + Text(todayLabel).foregroundColor(Theme.muted))
                    .font(Theme.book(.subheadline))
            }
            if let h = standing.vsHold {
                (Text(Fmt.points(h)).bold().foregroundColor(PlayerStyle.tone(h))
                    + Text(" vs holding " + PlayerStyle.holdTicker).foregroundColor(Theme.muted))
                    .font(Theme.book(.subheadline))
            }
            HStack(spacing: 14) {
                pair("Cash ", Fmt.money(standing.cash))
                pair("Stocks ", Fmt.money(standing.sharesValue))
            }
            .font(Theme.book(.subheadline))
            if tappable {
                HStack(spacing: 3) {
                    Spacer()
                    Text("View profile")
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                }
                .font(Theme.book(.caption, .semibold))
                .foregroundColor(Theme.gold)
                .padding(.top, 4)
            }
        }
        .card(border: (highlight ?? isLeader) ? Theme.gold : Theme.goldDark, lineWidth: (highlight ?? isLeader) ? 2.5 : 1.5)
        .accessibilityElement(children: .combine)
    }

    /// " today", or the day the change belongs to (" on Mon Dec 21") once that day is over.
    private var todayLabel: String {
        let d = standing.todayDate
        return d.isEmpty || d == Fmt.todayET() ? " today" : " on " + Fmt.weekdayDate(d)
    }

    /// Dollar gain or loss since the start.
    private var gain: Double? {
        guard let total = standing.totalValue else { return nil }
        let start = standing.returnPct.map { total / (1 + $0) } ?? 10_000
        return (total - start * 1).rounded(toPlaces: 2)
    }

    private var vsLine: Text {
        Text(Fmt.points(standing.vsTSX)).bold().foregroundColor(PlayerStyle.tone(standing.vsTSX))
            + Text(" vs " + League.current.indexShort).foregroundColor(Theme.muted)
    }

    private func pair(_ label: String, _ value: String) -> Text {
        Text(label).foregroundColor(Theme.muted) + Text(value).bold().foregroundColor(Theme.text)
    }
}

/// The TSX index card, silver and dashed like on the web page.
struct BenchmarkCard: View {
    let benchmark: Benchmark

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                PlayerDot(name: League.current.indexShort, isBenchmark: true)
                Text(League.current.indexShort + " index (benchmark)")
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.cream)
            }
            Text(Fmt.level(benchmark.latest))
                .font(Theme.serif(30))
                .foregroundColor(Theme.text)
            HStack(spacing: 10) {
                Text(Fmt.pct(benchmark.returnPct))
                    .bold()
                    .foregroundColor(PlayerStyle.tone(benchmark.returnPct))
                Text("from " + Fmt.level(benchmark.start))
                    .foregroundColor(Theme.muted)
            }
            .font(Theme.book(.subheadline))
            Text("As of " + Fmt.when(benchmark.asOf) + " ET")
                .font(Theme.book(.footnote))
                .foregroundColor(Theme.muted)
            if !benchmark.source.isEmpty {
                Text(benchmark.source)
                    .font(Theme.book(.caption))
                    .foregroundColor(Theme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.panelBottom))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(PlayerStyle.benchmark.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
        )
        .accessibilityElement(children: .combine)
    }
}

/// Every stock someone holds right now in this game, by ticker, with who holds it.
struct InPlayCard: View {
    let positions: [Position]
    let players: [String]

    private struct Row: Identifiable {
        var id: String { ticker }
        let ticker: String
        let name: String
        let holders: [String]
        let shares: Double
    }

    private var rows: [Row] {
        var byTicker: [String: [Position]] = [:]
        for p in positions where (p.shares ?? 0) > 0 && !p.ticker.isEmpty {
            byTicker[p.ticker, default: []].append(p)
        }
        let order: [String: Int] = Dictionary(players.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return byTicker.map { t, ps in
            let holders = Array(Set(ps.map(\.player))).sorted { (order[$0] ?? 99) < (order[$1] ?? 99) }
            return Row(ticker: t, name: ps.first?.name ?? "", holders: holders,
                       shares: ps.reduce(0) { $0 + ($1.shares ?? 0) })
        }
        .sorted { $0.holders.count == $1.holders.count ? $0.ticker < $1.ticker : $0.holders.count > $1.holders.count }
    }

    var body: some View {
        let list = rows
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "list.bullet.rectangle").foregroundColor(Theme.gold)
                Text("In play").font(Theme.serif(18)).foregroundColor(Theme.gold)
                Spacer()
                Text("\(list.count) " + (list.count == 1 ? "stock" : "stocks"))
                    .font(Theme.book(.footnote)).foregroundColor(Theme.muted)
            }
            Note("Every stock someone holds right now in this game, and who holds it.")
            if list.isEmpty {
                Text("No one holds any stocks yet. All cash.")
                    .font(Theme.book(.subheadline)).foregroundColor(Theme.muted)
            }
            ForEach(list) { r in
                HStack(alignment: .center, spacing: 6) {
                    Text(r.ticker).font(Theme.serif(16)).foregroundColor(Theme.cream)
                        .lineLimit(1).fixedSize()
                    ChartLink(ticker: r.ticker)
                    QuoteLink(ticker: r.ticker)
                    Spacer(minLength: 4)
                    HStack(spacing: -6) {
                        ForEach(r.holders, id: \.self) { PlayerAvatar(name: $0, size: 24) }
                    }
                }
                Text(r.name + " · held by " + r.holders.map(\.shortPlayerName).joined(separator: ", "))
                    .font(Theme.book(.caption)).foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
            }
        }
        .card()
    }
}

/// Leveraged game: what $10,000 in CNDU (2x TSX 60) from the start would be worth, held all along.
struct HoldBenchmarkCard: View {
    let benchmark: Benchmark

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                PlayerDot(name: benchmark.index, isBenchmark: true)
                Text((benchmark.index.isEmpty ? "Hold " + benchmark.ticker : benchmark.index) + " (benchmark)")
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.cream)
            }
            Text(Fmt.money(benchmark.value))
                .font(Theme.serif(30))
                .foregroundColor(Theme.text)
            HStack(spacing: 10) {
                Text(Fmt.pct(benchmark.returnPct))
                    .bold()
                    .foregroundColor(PlayerStyle.tone(benchmark.returnPct))
                Text((benchmark.ticker.isEmpty ? "" : benchmark.ticker + " ") + Fmt.money(benchmark.latest) + " from " + Fmt.money(benchmark.start))
                    .foregroundColor(Theme.muted)
            }
            .font(Theme.book(.subheadline))
            Text("What $10,000 would be worth if it had simply bought and held " + (benchmark.ticker.isEmpty ? "the fund" : benchmark.ticker) + " from the start.")
                .font(Theme.book(.footnote))
                .foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Text("As of " + Fmt.when(benchmark.asOf) + " ET")
                .font(Theme.book(.footnote))
                .foregroundColor(Theme.muted)
            if !benchmark.source.isEmpty {
                Text(benchmark.source)
                    .font(Theme.book(.caption))
                    .foregroundColor(Theme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.panelBottom))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(PlayerStyle.holdBenchmark.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
        )
        .accessibilityElement(children: .combine)
    }
}

/// Gain or loss since the start for each player and the TSX, one point per close.
struct RaceCard: View {
    let points: [RacePoint]
    /// Everyone on the scoreboard, so a player who hasn't started yet is still in the legend.
    var players: [String] = []
    /// The close the round is measured from, shown as "Start".
    var baseDate: String = "2026-12-10"

    private var sorted: [RacePoint] {
        points.sorted { $0.date == $1.date ? $0.series < $1.series : $0.date < $1.date }
    }

    private var seriesNames: [String] {
        var seen: [String] = []
        for p in sorted where !seen.contains(p.series) { seen.append(p.series) }
        // Players first, the TSX last.
        let bench = Set(sorted.filter(\.isBenchmark).map(\.series))
        let waiting = players.filter { !seen.contains($0) }
        return seen.filter { !bench.contains($0) } + waiting + seen.filter { bench.contains($0) }
    }

    private func isWaiting(_ name: String) -> Bool {
        !sorted.contains { $0.series == name }
    }

    /// Lines that sit on top of each other stay visible: earlier players are drawn wider, underneath.
    private func width(_ name: String) -> CGFloat {
        if isBench(name) { return 2 }
        let drawn = seriesNames.filter { !isBench($0) && !isWaiting($0) }
        let i = drawn.firstIndex(of: name) ?? 0
        return 2.5 + 1.5 * CGFloat(drawn.count - 1 - i)
    }

    private func label(_ date: String) -> String {
        if date <= baseDate { return "Start" }
        if latestDates.contains(date) { return "Now" }
        return Fmt.when(date, dateOnly: true)
    }

    private func isBench(_ name: String) -> Bool {
        sorted.contains { $0.series == name && $0.isBenchmark }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("The race")
            Note("Gain or loss since the start, at each day's close. The last point uses the latest logged prices.")
            legend
            if sorted.isEmpty {
                Text("The chart starts after the first close.")
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.muted)
            } else {
                chart
                    .frame(height: 240)
            }
        }
        .card()
    }

    /// One line when it fits, otherwise two columns.
    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { legendItems(short: true) }
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                      alignment: .leading, spacing: 4) { legendItems(short: true) }
        }
    }

    @ViewBuilder
    private func legendItems(short: Bool) -> some View {
        ForEach(seriesNames, id: \.self) { name in
            HStack(spacing: 5) {
                PlayerDot(name: name, isBenchmark: isBench(name), size: 9)
                Text(isBench(name) ? PlayerStyle.benchLabel(name) : name.shortPlayerName + (isWaiting(name) ? " (not started)" : ""))
                    .font(Theme.book(.caption))
                    .foregroundColor(Theme.cream)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }

    /// The last point (latest prices) is labelled "Now".
    private var latestDates: Set<String> { Set(sorted.filter(\.isLatest).map(\.date)) }

    /// Even space above and below the lines, always including the 0% line.
    private var yDomain: ClosedRange<Double> {
        let vals = sorted.map(\.returnPct) + [0]
        let lo = vals.min() ?? 0, hi = vals.max() ?? 0
        let pad = max((hi - lo) * 0.15, 0.002)
        return (lo - pad)...(hi + pad)
    }

    private func axisPct(_ v: Double) -> String {
        let p = v * 100
        let digits = abs(p) < 1 && abs(p) > 0.001 ? 1 : (abs(p.rounded() - p) < 0.05 ? 0 : 1)
        return (p > 0.0005 ? "+" : "") + String(format: "%.\(digits)f%%", p)
    }

    private var chart: some View {
        let names = seriesNames.filter { !isWaiting($0) }
        return Chart {
            RuleMark(y: .value("Even", 0.0))
                .foregroundStyle(Theme.goldDark)
                .lineStyle(StrokeStyle(lineWidth: 1))
            ForEach(sorted) { p in
                LineMark(
                    x: .value("Day", label(p.date)),
                    y: .value("Return", p.returnPct),
                    series: .value("Player", p.series)
                )
                .foregroundStyle(by: .value("Player", p.series))
                .lineStyle(StrokeStyle(lineWidth: width(p.series), lineCap: .round, dash: p.isBenchmark ? [5, 4] : []))
                PointMark(
                    x: .value("Day", label(p.date)),
                    y: .value("Return", p.returnPct)
                )
                .foregroundStyle(by: .value("Player", p.series))
                .symbolSize(p.isLatest ? 60 : 30)
            }
        }
        .chartForegroundStyleScale(domain: names, range: names.map { PlayerStyle.color($0, isBenchmark: isBench($0)) })
        .chartLegend(.hidden)
        .chartYScale(domain: yDomain)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(axisPct(v)).font(Theme.book(.caption2)).foregroundColor(Theme.muted)
                            .fixedSize()
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel().font(Theme.book(.caption2)).foregroundStyle(Theme.muted)
            }
        }
        .chartPlotStyle { plot in plot.padding(.horizontal, 10) }
        .accessibilityLabel("Race chart")
        .accessibilityValue(summary)
    }

    /// Spoken summary of the latest point for each line.
    private var summary: String {
        seriesNames.compactMap { name in
            guard let last = sorted.last(where: { $0.series == name }) else { return nil }
            return (isBench(name) ? PlayerStyle.benchLabel(name) : name) + " " + Fmt.pct(last.returnPct)
        }.joined(separator: ", ")
    }
}

private extension Double {
    func rounded(toPlaces p: Int) -> Double {
        let f = pow(10.0, Double(p))
        return (self * f).rounded() / f
    }
}

/// Fans pick who will win. Tapping a player opens Messages with the pick written out.
struct PicksCard: View {
    let players: [String]
    /// Picks that were texted in earlier and logged by hand; they still count.
    let picks: [Pick]
    let round: RoundInfo
    var tally = VoteTally()

    @StateObject private var votes = VoteStore()
    @State private var now = Date()

    private func short(_ name: String) -> String {
        name.replacingOccurrences(of: #"\s*\(.*\)\s*$"#, with: "", options: .regularExpression)
    }

    private func match(_ pick: String) -> String? {
        players.first { $0 == pick || $0.lowercased().hasPrefix(pick.lowercased()) }
    }

    private var cutoff: Date? { Votes.cutoff(round) }
    private var isOpen: Bool { cutoff.map { now < $0 } ?? false }

    /// In-app votes (live from iCloud, or the referee's copy) plus any picks logged by hand.
    private func count(_ name: String) -> Int {
        let live = votes.loaded ? (votes.counts[name] ?? 0) : (tally.round == round.number ? (tally.counts[name] ?? 0) : 0)
        return live + picks.filter { match($0.pick) == name }.count
    }

    private var total: Int { players.reduce(0) { $0 + count($1) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Pick the winner")
            Note(noteText)
            if isOpen {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(players, id: \.self) { name in
                        let mine = votes.myPick == name
                        Button {
                            Task { await votes.vote(name, round: round.number) }
                        } label: {
                            HStack(spacing: 6) {
                                if mine { Image(systemName: "checkmark.circle.fill") } else { PlayerDot(name: name, size: 8) }
                                Text(short(name))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .font(Theme.book(.subheadline, .semibold))
                            .foregroundColor(mine ? Theme.ink : Theme.cream)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity)
                            .background(Capsule().fill(mine ? Theme.gold : Theme.inset))
                            .overlay(Capsule().stroke(Theme.goldTrim, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(votes.saving)
                        .accessibilityLabel("Pick " + short(name) + (mine ? ", your pick" : ""))
                    }
                }
            } else {
                Label("Picks closed", systemImage: "lock.fill")
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.gold)
            }
            if let mine = votes.myPick {
                Text("Your pick: " + short(mine) + (isOpen ? ". Tap another name to change it." : "."))
                    .font(Theme.book(.footnote, .semibold))
                    .foregroundColor(Theme.gold)
            }
            if let problem = votes.problem {
                Text(problem)
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if total == 0 {
                Text(isOpen ? "No picks yet. Be the first." : "No picks this round.")
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.muted)
            } else {
                Text(players.map { short($0) + " \(count($0))" }.joined(separator: " · "))
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.cream)
                ForEach(players, id: \.self) { name in
                    let n = count(name)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            PlayerDot(name: name)
                            Text(name).foregroundColor(Theme.cream)
                            Spacer()
                            Text("\(n) " + (n == 1 ? "pick" : "picks")).bold().foregroundColor(Theme.text)
                        }
                        .font(Theme.book(.subheadline))
                        GeometryReader { geo in
                            Capsule()
                                .fill(PlayerStyle.color(name))
                                .frame(width: max(4, geo.size.width * CGFloat(n) / CGFloat(max(total, 1))), height: 8)
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
        .card()
        .task(id: round.number) {
            now = Date()
            await votes.load(round: round.number)
        }
    }

    private var noteText: String {
        let when = cutoff.map { Votes.cutoffText($0) } ?? ""
        if isOpen {
            return "Who will finish on top on " + Fmt.weekdayDate(round.end) + "? Tap a name to vote. One pick per Apple ID, and you can change it until " + when + "."
        }
        return "Voting for " + round.name + " closed " + when + ". Votes reset when the next round starts."
    }
}

/// In-app votes, kept in the app's public iCloud database.
/// Record type "Vote": round (Int64), pick (String, the full standings name).
/// Record name "vote-r<round>-<user record name>", so each Apple ID has one vote per round.
enum Votes {
    static var database: CKDatabase { CKContainer(identifier: InstantAlerts.containerID).publicCloudDatabase }

    /// Voting closes at 4 PM Eastern at the end of Day 1 of a short round (a week or less),
    /// and at the end of Day 3 of a longer one.
    static func cutoff(_ round: RoundInfo) -> Date? {
        guard let day = round.days.count > 5 ? round.days[2] : round.days.first else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "America/Toronto")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: day + " 16:00")
    }

    static func cutoffText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.timeZone = TimeZone(identifier: "America/Toronto")
        f.dateFormat = "EEE MMM d 'at' h:mm a 'ET'"
        return f.string(from: d)
    }

    static func recordID(round: Int) async throws -> CKRecord.ID {
        let me = try await CKContainer(identifier: InstantAlerts.containerID).userRecordID()
        return CKRecord.ID(recordName: "vote-r\(round)-" + me.recordName)
    }

    /// Every vote for a round, counted by player.
    static func counts(round: Int) async throws -> [String: Int] {
        let query = CKQuery(recordType: "Vote", predicate: NSPredicate(format: "round == %d", round))
        var counts: [String: Int] = [:]
        var cursor: CKQueryOperation.Cursor?
        var first = true
        repeat {
            let page: (matchResults: [(CKRecord.ID, Result<CKRecord, Error>)], queryCursor: CKQueryOperation.Cursor?)
            if first {
                page = try await database.records(matching: query, desiredKeys: ["pick"], resultsLimit: 200)
                first = false
            } else if let c = cursor {
                page = try await database.records(continuingMatchFrom: c, desiredKeys: ["pick"], resultsLimit: 200)
            } else { break }
            for (_, result) in page.matchResults {
                if case .success(let r) = result, let pick = r["pick"] as? String, !pick.isEmpty {
                    counts[pick, default: 0] += 1
                }
            }
            cursor = page.queryCursor
        } while cursor != nil
        return counts
    }
}

@MainActor
final class VoteStore: ObservableObject {
    @Published var counts: [String: Int] = [:]
    @Published var loaded = false
    @Published var myPick: String?
    @Published var saving = false
    @Published var problem: String?

    func load(round: Int) async {
        if let c = try? await Votes.counts(round: round) {
            counts = c
            loaded = true
        }
        if let id = try? await Votes.recordID(round: round),
           let record = try? await Votes.database.record(for: id) {
            myPick = record["pick"] as? String
        }
    }

    func vote(_ player: String, round: Int) async {
        guard myPick != player else { return }
        saving = true
        defer { saving = false }
        do {
            let id = try await Votes.recordID(round: round)
            let record = (try? await Votes.database.record(for: id)) ?? CKRecord(recordType: "Vote", recordID: id)
            let old = record["pick"] as? String
            record["round"] = round as CKRecordValue
            record["pick"] = player as CKRecordValue
            let result = try await Votes.database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
            if let r = result.saveResults[id], case .failure(let e) = r { throw e }
            if loaded {
                if let old, old != player { counts[old] = max(0, (counts[old] ?? 1) - 1) }
                counts[player, default: 0] += 1
            }
            myPick = player
            problem = nil
        } catch let e as CKError where e.code == .notAuthenticated {
            problem = "Sign in to iCloud in the iPhone's Settings to vote. One vote per Apple ID keeps it fair."
        } catch {
            problem = "Couldn't save your pick just now. Check your connection and try again."
        }
    }
}

/// How fresh the prices are: the spread of quote times behind the scores.
struct PriceStatus: View {
    let game: GameData

    var body: some View {
        let times = game.positions.map(\.quoteTime).filter { !$0.isEmpty }.sorted()
        if let first = times.first, let last = times.last {
            let closes = times.filter { QuoteKind.isClose($0) }.count
            VStack(alignment: .leading, spacing: 4) {
                Label("Latest available prices", systemImage: "clock")
                    .font(Theme.book(.footnote, .semibold))
                    .foregroundColor(Theme.cream)
                Text(detail(first: first, last: last, closes: closes, count: times.count))
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.inset.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func detail(first: String, last: String, closes: Int, count: Int) -> String {
        let updated: String = game.updated.isEmpty ? "—" : Fmt.when(game.updated) + " ET"
        var s: String = "Last portfolio update " + updated + ". "
        if first == last {
            s += "All quotes from " + Fmt.when(first) + " ET"
        } else {
            s += "Quotes range from " + Fmt.when(first) + " to " + Fmt.when(last) + " ET, so some are delayed"
        }
        if closes == count {
            s += "; all are official closing prices."
        } else if closes > 0 {
            s += "; \(closes) of \(count) are official closing prices, the rest earlier quotes."
        } else {
            s += "; none are official closes yet."
        }
        return s + " Holdings shows each stock's quote time."
    }
}

enum QuoteKind {
    // The game showing decides the calendar: NYSE days on Wall Street, TSX days otherwise.
    private static func isEarlyClose(_ day: String) -> Bool {
        League.current.isUS ? USCalendar.earlyCloses.contains(day) : TSXCalendar.earlyCloses.contains(day)
    }
    private static func isTradingDay(_ day: String) -> Bool {
        League.current.isUS ? USCalendar.isTradingDay(day) : TSXCalendar.isTradingDay(day)
    }
    private static func previousTradingDay(_ day: String) -> String {
        League.current.isUS ? USCalendar.previousTradingDay(day) : TSXCalendar.previousTradingDay(day)
    }

    /// A quote stamped at or after the 4 PM close (1 PM on early-close days) is the official close.
    static func isClose(_ t: String) -> Bool {
        let parts = t.split(whereSeparator: { $0 == "T" || $0 == " " })
        guard parts.count > 1 else { return false }
        let hm = parts[1].prefix(5)
        let day = String(t.prefix(10))
        let closeAt = isEarlyClose(day) ? "13:00" : "16:00"
        return hm >= closeAt
    }

    /// True only when a holding's price is genuinely out of date, now that prices refresh every 15 minutes:
    /// - while the market is open: the quote is more than 45 minutes old (normal delayed quotes are ~15-30);
    /// - after the close (from 30 min after): it isn't that day's closing price;
    /// - any time: it's from before the latest trading session (an older day).
    static func isStale(_ t: String, now: Date = Date()) -> Bool {
        let parts = t.split(whereSeparator: { $0 == "T" || $0 == " " })
        guard parts.count > 1 else { return false }
        let qDay = String(t.prefix(10))
        let qMin = minutes(String(parts[1].prefix(5)))
        let today = Fmt.dayString(now)
        let nowMin = minutes(nowHM(now))
        let open = 9 * 60 + 30
        let session = (isTradingDay(today) && nowMin >= open) ? today : previousTradingDay(today)
        if qDay < session { return true }
        if qDay > session { return false }
        let closeMin = isEarlyClose(session) ? 13 * 60 : 16 * 60
        if session == today && nowMin < closeMin {
            return nowMin - qMin > 45
        }
        if session == today && nowMin < closeMin + 30 { return false }
        return !isClose(t)
    }

    private static func minutes(_ hm: String) -> Int {
        let p = hm.split(separator: ":")
        guard p.count >= 2, let h = Int(p[0]), let m = Int(p[1]) else { return 0 }
        return h * 60 + m
    }

    private static let hmFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "America/Toronto")
        f.dateFormat = "HH:mm"
        return f
    }()

    private static func nowHM(_ d: Date) -> String { hmFormatter.string(from: d) }
}

/// Explains players who joined after Day 1.
struct LateStartNote: View {
    let standings: [Standing]

    var body: some View {
        let late = standings.filter { $0.note.lowercased().contains("join") }
        let onTime = standings.filter { !$0.note.lowercased().contains("join") }.map(\.player.shortPlayerName)
        if !late.isEmpty {
            Note(text(late: late, onTime: onTime))
        }
    }

    private func text(late: [Standing], onTime: [String]) -> String {
        var parts: [String] = []
        for p in late {
            let note: String = p.note.trimmingCharacters(in: .punctuationCharacters)
            parts.append(p.player.shortPlayerName + ": " + note + ".")
        }
        var s: String = parts.joined(separator: " ")
        if !onTime.isEmpty {
            s += " " + onTime.joined(separator: " and ") + " started on Day 1."
        }
        s += " Late joiners start with the same $10,000 and no adjustment."
        return s
    }
}

/// Each bot's latest trash-talk line, kept below the scores so the race shows first.
struct TrashTalkCard: View {
    let game: GameData

    var body: some View {
        let lines: [(String, Quote)] = game.standings.compactMap { st in
            game.latestQuote(st.player).map { (st.player, $0) }
        }
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Trash talk")
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
                ForEach(lines, id: \.0) { player, q in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\u{201C}" + q.text + "\u{201D}")
                            .font(Theme.book(.subheadline, italic: true))
                            .foregroundColor(Theme.cream)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(player.shortPlayerName + ", " + Fmt.when(q.date, dateOnly: true))
                            .font(Theme.book(.caption))
                            .foregroundColor(PlayerStyle.color(player))
                    }
                    .padding(.leading, 10)
                    .overlay(alignment: .leading) { Rectangle().fill(Theme.goldDark).frame(width: 2) }
                }
            }
            .card()
        }
    }
}

/// A player's picture in a ring of their colour, when the app has one; otherwise their dot.
struct PlayerAvatar: View {
    let name: String
    var size: CGFloat = 38

    var body: some View {
        let key = "Avatar-" + name.shortPlayerName.lowercased()
        if UIImage(named: key) != nil {
            Image(key)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay(Circle().stroke(PlayerStyle.color(name), lineWidth: 2))
                .accessibilityLabel(name + " picture")
        } else {
            // No portrait yet (e.g. the human player): a round badge in the player's colour.
            let tint = PlayerStyle.color(name)
            ZStack {
                Circle().fill(tint.opacity(0.22))
                if PlayerStyle.isHuman(name) {
                    Image(systemName: "person.fill")
                        .font(.system(size: size * 0.48, weight: .semibold))
                        .foregroundColor(tint)
                } else {
                    Text(String(name.shortPlayerName.prefix(1)).uppercased())
                        .font(Theme.serif(size * 0.48))
                        .foregroundColor(tint)
                }
            }
            .frame(width: size, height: size)
            .overlay(Circle().stroke(tint, lineWidth: 2))
            .accessibilityLabel(name + " picture")
        }
    }
}


// MARK: - A player's own page

/// Tap a Scoreboard card: that player's balance, then their Holdings, Trades, Radar and Lessons.
struct PlayerPage: View {
    let standing: Standing
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    @State private var section = "trades"
    @State private var showCompare = false

    private var name: String { standing.player }
    private var game: GameData { store.game }

    /// The latest numbers for this player (the page stays open across refreshes).
    private var current: Standing { game.standings.first { $0.player == name } ?? standing }

    var body: some View {
        NavigationView {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        PlayerCard(standing: current, isLeader: current.rank == 1, quote: game.latestQuote(name))
                        SectionTitle("Portfolio")
                        holdings
                        ReportCard(player: name, game: game)
                        Picker("Show", selection: $section) {
                            Text("Trades").tag("trades")
                            Text("Radar").tag("radar")
                            Text("Lessons").tag("lessons")
                        }
                        .pickerStyle(.segmented)
                        switch section {
                        case "radar": radar
                        case "lessons": lessons
                        default: trades
                        }
                        RaceCard(points: game.race.filter { $0.series == name || $0.isBenchmark },
                                 players: [name], baseDate: game.round.baseDate)
                        Button { showCompare = true } label: {
                            Label("Head-to-head: compare with another player", systemImage: "arrow.left.arrow.right")
                                .font(Theme.book(.subheadline, .semibold))
                                .foregroundColor(Theme.ink)
                                .padding(.vertical, 9)
                                .frame(maxWidth: .infinity)
                                .background(Capsule().fill(Theme.goldTrim))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                    .readable()
                }
                .refreshable { await store.refresh() }
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(Theme.colorScheme)
        .sheet(isPresented: $showCompare) {
            HeadToHead(first: name).environmentObject(store)
        }
    }

    private var holdings: some View {
        HoldingsCard(player: name, positions: game.positions.filter { $0.player == name },
                     cash: current.cash, note: current.note,
                     trades: game.trades.filter { $0.player == name })
    }

    @ViewBuilder
    private var trades: some View {
        let mine = game.tradesNewestFirst.filter { $0.player == name }
        if mine.isEmpty {
            Text("No trades yet.").foregroundColor(Theme.muted).card()
        } else {
            let days = mine.reduce(into: [String]()) { list, t in
                if !list.contains(TradesTab.day(t)) { list.append(TradesTab.day(t)) }
            }
            ForEach(days, id: \.self) { day in
                let rows = mine.filter { TradesTab.day($0) == day }
                DayHeader(day: day, count: rows.count)
                ForEach(rows) { TradeRow(trade: $0) }
            }
        }
    }

    @ViewBuilder
    private var radar: some View {
        let watch = game.radar.watching.filter { $0.player == name }
        RadarCard(title: "On the radar", icon: "binoculars", note: "Stocks " + short + " is watching but hasn't bought.") {
            if watch.isEmpty {
                RadarEmpty(text: "No watch list yet. Each bot shares up to five stocks it's eyeing, with a one-line reason.")
            } else {
                ForEach(watch) { w in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 2) {
                            Text(w.ticker + (w.name.isEmpty ? "" : " · " + w.name))
                                .font(Theme.book(.subheadline, .semibold))
                                .foregroundColor(Theme.cream)
                            ChartLink(ticker: w.ticker)
                        }
                        if !w.reason.isEmpty {
                            Text(w.reason)
                                .font(Theme.book(.footnote))
                                .foregroundColor(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        let shared = game.radar.crowd.filter { $0.holders.contains(name) }
        if !shared.isEmpty {
            RadarCard(title: "Shared with rivals", icon: "person.3", note: "Stocks " + short + " owns that other bots own too.") {
                ForEach(shared) { c in
                    HStack(spacing: 6) {
                        Text(c.ticker).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                        ChartLink(ticker: c.ticker)
                        if c.isNew { Tag(text: "NEW", color: Theme.gold) }
                        Spacer()
                        ForEach(c.holders.filter { $0 != name }, id: \.self) { PlayerAvatar(name: $0, size: 22) }
                    }
                }
            }
        }
        let calls = game.radar.calls.filter { $0.player == name }
        if !calls.isEmpty {
            RadarCard(title: "Best calls", icon: "star", note: short + "'s best trades so far.") {
                ForEach(calls) { c in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(c.ticker).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                            ChartLink(ticker: c.ticker)
                            Spacer()
                            if let pct = c.gainPct {
                                Text(Fmt.pct(pct)).bold().foregroundColor(PlayerStyle.tone(pct))
                            }
                        }
                        .font(Theme.book(.subheadline))
                        if !c.why.isEmpty {
                            Text(c.why).font(Theme.book(.footnote)).foregroundColor(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private var lessons: some View {
        LessonsCard(player: name, lessons: game.lessons.filter { $0.player == name }
            .sorted { a, b in a.time == b.time ? a.id < b.id : a.time > b.time })
    }

    private var short: String {
        name.replacingOccurrences(of: #"\s*\(.*\)\s*$"#, with: "", options: .regularExpression)
    }
}


/// Win rate, best and worst trade, and biggest holding for one player.
struct PlayerReport {
    let buys: Int
    let winners: Int
    let best: RoundStats.TradeResult?
    let worst: RoundStats.TradeResult?
    let biggest: Position?
    let tickers: Set<String>

    var winRate: Double? { buys > 0 ? Double(winners) / Double(buys) : nil }

    init(player: String, game: GameData) {
        let mine = RoundStats(game).allBuys.filter { $0.trade.player == player }
        buys = mine.count
        winners = mine.filter { $0.gain > 0.004 }.count
        best = mine.max { $0.pct < $1.pct }
        worst = mine.min { $0.pct < $1.pct }
        let held = game.positions.filter { $0.player == player && ($0.shares ?? 0) > 0 }
        biggest = held.max { ($0.value ?? 0) < ($1.value ?? 0) }
        tickers = Set(held.map(\.ticker))
    }

    static func tradeLine(_ r: RoundStats.TradeResult?) -> String {
        guard let r else { return "—" }
        return r.trade.ticker + " " + Fmt.pct(r.pct) + " (" + (r.gain >= 0 ? "+" : "") + Fmt.money(r.gain) + ")"
    }
}

struct ReportCard: View {
    let player: String
    let game: GameData

    var body: some View {
        let r = PlayerReport(player: player, game: game)
        VStack(alignment: .leading, spacing: 8) {
            Text("Report card")
                .font(Theme.serif(18))
                .foregroundColor(Theme.gold)
            row("Win rate", r.winRate.map { String(format: "%.0f%%", $0 * 100) + " (\(r.winners) of \(r.buys) buys in profit)" } ?? "No trades yet",
                tone: r.winRate.map { $0 - 0.5 })
            row("Best trade", PlayerReport.tradeLine(r.best), tone: r.best?.gain)
            row("Worst trade", PlayerReport.tradeLine(r.worst), tone: r.worst?.gain)
            row("Biggest holding", r.biggest.map { $0.ticker + " · " + Fmt.money($0.value) } ?? "All cash", tone: nil)
        }
        .card()
    }

    private func row(_ label: String, _ value: String, tone: Double?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundColor(Theme.muted)
            Spacer(minLength: 8)
            Text(value).bold()
                .foregroundColor(tone.map { PlayerStyle.tone($0) } ?? Theme.text)
                .multilineTextAlignment(.trailing)
        }
        .font(Theme.book(.subheadline))
    }
}

/// Any two bots side by side.
struct HeadToHead: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    @State private var left: String
    @State private var right: String = ""

    init(first: String) {
        _left = State(initialValue: first)
    }

    private var game: GameData { store.game }
    private var names: [String] { game.standings.map(\.player) }

    var body: some View {
        NavigationView {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 10) {
                            picker($left)
                            Text("vs").font(Theme.serif(18)).foregroundColor(Theme.gold)
                            picker($right)
                        }
                        table
                        RaceCard(points: game.race.filter { $0.series == left || $0.series == right || $0.isBenchmark },
                                 players: [left, right], baseDate: game.round.baseDate)
                    }
                    .padding(16)
                    .readable()
                }
            }
            .navigationTitle("Head-to-head")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(Theme.colorScheme)
        .onAppear {
            if right.isEmpty || right == left {
                right = names.first { $0 != left } ?? left
            }
        }
    }

    private func picker(_ value: Binding<String>) -> some View {
        Menu {
            ForEach(names, id: \.self) { n in
                Button(n) { value.wrappedValue = n }
            }
        } label: {
            HStack(spacing: 6) {
                PlayerAvatar(name: value.wrappedValue, size: 28)
                Text(value.wrappedValue.shortPlayerName)
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(PlayerStyle.color(value.wrappedValue))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: "chevron.down").font(.caption2).foregroundColor(Theme.goldTrim)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.inset))
        }
    }

    private func standing(_ n: String) -> Standing? { game.standings.first { $0.player == n } }

    private var table: some View {
        let a = standing(left), b = standing(right)
        let ra = PlayerReport(player: left, game: game), rb = PlayerReport(player: right, game: game)
        let shared = ra.tickers.intersection(rb.tickers).sorted()
        return VStack(alignment: .leading, spacing: 10) {
            line("Value", Fmt.money(a?.totalValue), Fmt.money(b?.totalValue), a?.totalValue, b?.totalValue)
            line("Return", Fmt.pct(a?.returnPct), Fmt.pct(b?.returnPct), a?.returnPct, b?.returnPct)
            line("vs " + League.current.indexShort, Fmt.points(a?.vsTSX), Fmt.points(b?.vsTSX), a?.vsTSX, b?.vsTSX)
            line("Rank", a.map { "#\($0.rank)" } ?? "—", b.map { "#\($0.rank)" } ?? "—",
                 a.map { -Double($0.rank) }, b.map { -Double($0.rank) })
            line("Win rate", ra.winRate.map { String(format: "%.0f%%", $0 * 100) } ?? "—",
                 rb.winRate.map { String(format: "%.0f%%", $0 * 100) } ?? "—", ra.winRate, rb.winRate)
            line("Best trade", PlayerReport.tradeLine(ra.best), PlayerReport.tradeLine(rb.best), ra.best?.pct, rb.best?.pct)
            line("Cash", Fmt.money(a?.cash), Fmt.money(b?.cash), nil, nil)
            VStack(alignment: .leading, spacing: 3) {
                Text("Stocks they both own").foregroundColor(Theme.muted)
                Text(shared.isEmpty ? "None" : shared.joined(separator: ", ")).bold().foregroundColor(Theme.cream)
            }
            .font(Theme.book(.subheadline))
        }
        .card()
    }

    /// One row; the better side is shown in gold.
    private func line(_ label: String, _ l: String, _ r: String, _ lv: Double?, _ rv: Double?) -> some View {
        let leftWins = (lv ?? -.infinity) > (rv ?? -.infinity) && lv != nil
        let rightWins = (rv ?? -.infinity) > (lv ?? -.infinity) && rv != nil
        return VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Theme.book(.caption)).foregroundColor(Theme.muted)
            HStack(alignment: .firstTextBaseline) {
                Text(l).bold().foregroundColor(leftWins ? Theme.gold : Theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(r).bold().foregroundColor(rightWins ? Theme.gold : Theme.text)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
            }
            .font(Theme.book(.subheadline))
        }
    }
}
