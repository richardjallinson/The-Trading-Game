import SwiftUI
import Charts

/// Standings, the TSX benchmark and the race chart.
struct ScoreboardTab: View {
    @EnvironmentObject var store: DataStore

    var body: some View {
        GamePage {
            HeaderView()
            LedeView(game: store.game)
            if store.game.standings.isEmpty {
                Text(store.hasLoadedOnce ? "No scores yet." : "Loading the scores…")
                    .foregroundColor(Theme.muted)
                    .card()
            }
            ForEach(Array(store.game.standings.enumerated()), id: \.element.id) { i, s in
                PlayerCard(standing: s, isLeader: isLeader(i))
            }
            if let b = store.game.benchmark {
                BenchmarkCard(benchmark: b)
            }
            RaceCard(points: store.game.race, players: store.game.standings.map(\.player))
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
                .font(.body)
                .foregroundColor(Theme.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func fullText(_ top: Standing) -> Text {
        guard let b = game.benchmark else { return leadText(top) }
        return leadText(top)
            + Text(" The TSX is ")
            + Text(Fmt.pct(b.returnPct)).bold().foregroundColor(PlayerStyle.tone(b.returnPct))
            + Text(" since the Dec 10 close.")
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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                PlayerDot(name: standing.player)
                Text(standing.player)
                    .font(.headline)
                    .foregroundColor(Theme.cream)
                Spacer()
                Text("#\(standing.rank)")
                    .font(Theme.serif(16))
                    .foregroundColor(Theme.goldTrim)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.money(standing.totalValue))
                    .font(Theme.serif(34))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                if let g = gain {
                    Text((g > 0.004 ? "+" : "") + Fmt.money(g))
                        .font(Theme.serif(22))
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
            .font(.subheadline)
            HStack(spacing: 14) {
                pair("Cash ", Fmt.money(standing.cash))
                pair("Stocks ", Fmt.money(standing.sharesValue))
            }
            .font(.subheadline)
            if !standing.note.isEmpty {
                Text(standing.note)
                    .font(.footnote)
                    .foregroundColor(Theme.goldTrim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card(border: isLeader ? Theme.gold : Theme.goldDark, lineWidth: isLeader ? 2.5 : 1.5)
        .accessibilityElement(children: .combine)
    }

    /// Dollar gain or loss since the start.
    private var gain: Double? {
        guard let total = standing.totalValue else { return nil }
        let start = standing.returnPct.map { total / (1 + $0) } ?? 10_000
        return (total - start * 1).rounded(toPlaces: 2)
    }

    private var vsLine: Text {
        Text(Fmt.points(standing.vsTSX)).bold().foregroundColor(PlayerStyle.tone(standing.vsTSX))
            + Text(" vs TSX").foregroundColor(Theme.muted)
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
                PlayerDot(name: "TSX", isBenchmark: true)
                Text("TSX index (benchmark)")
                    .font(.headline)
                    .foregroundColor(Theme.cream)
            }
            Text(Fmt.level(benchmark.latest))
                .font(Theme.serif(34))
                .foregroundColor(Theme.text)
            HStack(spacing: 10) {
                Text(Fmt.pct(benchmark.returnPct))
                    .bold()
                    .foregroundColor(PlayerStyle.tone(benchmark.returnPct))
                Text("from " + Fmt.level(benchmark.start))
                    .foregroundColor(Theme.muted)
            }
            .font(.subheadline)
            Text("As of " + Fmt.when(benchmark.asOf) + " ET")
                .font(.footnote)
                .foregroundColor(Theme.muted)
            if !benchmark.source.isEmpty {
                Text(benchmark.source)
                    .font(.caption)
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

/// Gain or loss since the start for each player and the TSX, one point per close.
struct RaceCard: View {
    let points: [RacePoint]
    /// Everyone on the scoreboard, so a player who hasn't started yet is still in the legend.
    var players: [String] = []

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
        date <= "2026-12-10" ? "Start" : Fmt.when(date, dateOnly: true)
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
                    .font(.footnote)
                    .foregroundColor(Theme.muted)
            } else {
                chart
                    .frame(height: 240)
            }
        }
        .card()
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(seriesNames, id: \.self) { name in
                HStack(spacing: 6) {
                    PlayerDot(name: name, isBenchmark: isBench(name), size: 9)
                    Text(isBench(name) ? "TSX" : name + (isWaiting(name) ? " (starts Dec 14)" : ""))
                        .font(.caption)
                        .foregroundColor(Theme.cream)
                }
            }
        }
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
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(Fmt.pct(v)).font(.caption2).foregroundColor(Theme.muted)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel().foregroundStyle(Theme.muted)
            }
        }
        .accessibilityLabel("Race chart")
        .accessibilityValue(summary)
    }

    /// Spoken summary of the latest point for each line.
    private var summary: String {
        seriesNames.compactMap { name in
            guard let last = sorted.last(where: { $0.series == name }) else { return nil }
            return (isBench(name) ? "TSX" : name) + " " + Fmt.pct(last.returnPct)
        }.joined(separator: ", ")
    }
}

private extension Double {
    func rounded(toPlaces p: Int) -> Double {
        let f = pow(10.0, Double(p))
        return (self * f).rounded() / f
    }
}
