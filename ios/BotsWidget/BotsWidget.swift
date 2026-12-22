import WidgetKit
import SwiftUI

/// Home Screen and Lock Screen widgets with the live standings.
/// The widget downloads data/game.json itself about every 30 minutes (iOS may stretch that).

struct StandingsEntry: TimelineEntry {
    let date: Date
    let game: GameData
    let isPlaceholder: Bool
}

struct StandingsProvider: TimelineProvider {
    func placeholder(in context: Context) -> StandingsEntry {
        StandingsEntry(date: Date(), game: GameFeed.cached() ?? GameData(), isPlaceholder: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (StandingsEntry) -> Void) {
        if let cached = GameFeed.cached() {
            completion(StandingsEntry(date: Date(), game: cached, isPlaceholder: false))
            return
        }
        Task {
            let game = (try? await GameFeed.fetch().get()) ?? GameData()
            completion(StandingsEntry(date: Date(), game: game, isPlaceholder: false))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StandingsEntry>) -> Void) {
        Task {
            let game = (try? await GameFeed.fetch().get()) ?? GameFeed.cached() ?? GameData()
            let entry = StandingsEntry(date: Date(), game: game, isPlaceholder: false)
            let next = Date(timeIntervalSinceNow: 30 * 60)
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }
}

// MARK: Views

struct StandingsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StandingsEntry

    private var rows: [Standing] { entry.game.standings }

    var body: some View {
        switch family {
        case .accessoryInline:
            inline
        case .accessoryRectangular:
            rectangular
        case .systemMedium:
            medium
        default:
            small
        }
    }

    private var emptyText: some View {
        Text("Scores appear after the first update.")
            .font(Theme.book(.caption))
            .foregroundColor(Theme.muted)
    }

    private var title: some View {
        Text("Bots vs. Bay Street")
            .font(Theme.serif(13))
            .foregroundColor(Theme.gold)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    /// As many players as fit: all five with the TSX line, then five without it, then the top four.
    /// (Five play now: four bots and the human player. The fifth used to be cut off.)
    private var small: some View {
        ViewThatFits(in: .vertical) {
            smallBody(count: 5, showIndex: true)
            smallBody(count: 5, showIndex: false)
            smallBody(count: 4, showIndex: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetBackground()
    }

    private func smallBody(count: Int, showIndex: Bool) -> some View {
        VStack(alignment: .leading, spacing: min(rows.count, count) > 4 ? 3 : 5) {
            title
            if rows.isEmpty { emptyText }
            ForEach(rows.prefix(count)) { s in
                HStack(spacing: 5) {
                    PlayerDot(name: s.player, size: 7)
                    Text(s.player.shortPlayerName)
                        .font(Theme.book(.caption, .semibold))
                        .foregroundColor(Theme.cream)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(Fmt.pct(s.returnPct))
                        .font(Theme.book(.caption, .bold))
                        .foregroundColor(PlayerStyle.tone(s.returnPct))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if showIndex, let b = entry.game.benchmark {
                Text("TSX " + Fmt.pct(b.returnPct))
                    .font(Theme.book(.caption2))
                    .foregroundColor(Theme.muted)
            }
        }
    }

    /// All five players when they fit (in smaller text if needed), otherwise the top four as before.
    private var medium: some View {
        ViewThatFits(in: .vertical) {
            mediumBody(count: 5, compact: false)
            mediumBody(count: 5, compact: true)
            mediumBody(count: 4, compact: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetBackground()
    }

    private func mediumBody(count: Int, compact: Bool) -> some View {
        let rowStyle: Font.TextStyle = compact ? .footnote : .subheadline
        return VStack(alignment: .leading, spacing: compact ? 3 : 6) {
            HStack {
                title
                Spacer()
                Text(entry.game.round.name + " · " + entry.game.round.dayLine)
                    .font(Theme.book(.caption2, .heavy))
                    .foregroundColor(Theme.goldTrim)
                    .lineLimit(1)
            }
            if rows.isEmpty { emptyText }
            ForEach(rows.prefix(count)) { s in
                HStack(spacing: 6) {
                    Text("#\(s.rank)")
                        .font(Theme.serif(12))
                        .foregroundColor(Theme.goldTrim)
                        .frame(width: 22, alignment: .leading)
                    PlayerDot(name: s.player, size: 8)
                    Text(s.player)
                        .font(Theme.book(rowStyle, .semibold))
                        .foregroundColor(Theme.cream)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(Fmt.money(s.totalValue))
                        .font(Theme.book(rowStyle))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                    Text(Fmt.pct(s.returnPct))
                        .font(Theme.book(rowStyle, .bold))
                        .foregroundColor(PlayerStyle.tone(s.returnPct))
                        .frame(width: 62, alignment: .trailing)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            HStack {
                if let b = entry.game.benchmark {
                    Text("TSX " + Fmt.pct(b.returnPct))
                }
                Spacer()
                if !entry.game.updated.isEmpty {
                    Text("Updated " + Fmt.when(entry.game.updated) + " ET")
                }
            }
            .font(Theme.book(.caption2))
            .foregroundColor(Theme.muted)
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Bots vs. Bay Street")
                .font(Theme.book(.caption2, .bold))
                .widgetAccentable()
            if rows.isEmpty {
                Text("No scores yet").font(Theme.book(.caption))
            }
            ForEach(rows.prefix(3)) { s in
                HStack {
                    Text(s.player.shortPlayerName)
                    Spacer(minLength: 2)
                    Text(Fmt.pct(s.returnPct))
                }
                .font(Theme.book(.caption))
                .lineLimit(1)
            }
        }
        .widgetBackground(accessory: true)
    }

    private var inline: some View {
        Group {
            if let top = rows.first {
                Text(top.player.shortPlayerName + " leads " + Fmt.pct(top.returnPct))
            } else {
                Text("Bots vs. Bay Street")
            }
        }
        .widgetBackground(accessory: true)
    }
}

private extension View {
    /// Navy background on iOS 17 and later (required there), and on iOS 16.
    @ViewBuilder
    func widgetBackground(accessory: Bool = false) -> some View {
        let navy = LinearGradient(colors: [Theme.bgTop, Theme.bg], startPoint: .top, endPoint: .bottom)
        if #available(iOSApplicationExtension 17.0, *) {
            if accessory {
                containerBackground(for: .widget) { Color.clear }
            } else {
                containerBackground(for: .widget) { navy }
            }
        } else {
            if accessory {
                self
            } else {
                padding().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(navy)
            }
        }
    }
}

@main
struct StandingsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Standings", provider: StandingsProvider()) { entry in
            StandingsWidgetView(entry: entry)
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName("Standings")
        .description("Who's winning Bots vs. Bay Street, with each player's gain or loss and the TSX.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}
