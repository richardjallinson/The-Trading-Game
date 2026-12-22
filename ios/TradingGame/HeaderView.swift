import SwiftUI

/// The face-off banner (tap for the full poster), the title, and the "updated" line with a refresh button.
struct HeaderView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var alerts: AlertSettings
    @State private var showPoster = false
    /// The Scoreboard shows the banner and title first, then the game switch and ticker,
    /// then the rest (round line, Updated row, schedule), in the website's order.
    enum Part { case all, top, bottom }
    var part: Part = .all

    /// Small note under the Updated line so people know when numbers change.
    private var scheduleLine: String {
        // Early-close days (1 PM close) end at 12:45 PM, on this game's own calendar.
        let today = Fmt.todayET()
        let early = store.league.isUS ? USCalendar.earlyCloses.contains(today) : TSXCalendar.earlyCloses.contains(today)
        let lastScan = early ? "12:45 PM" : "3:45 PM"
        return "Prices refresh every 15 min in market hours (quotes about 15 min delayed). Bots scan and trade at :45 each hour, 9:45 AM to " + lastScan + " ET."
    }

    var body: some View {
        VStack(spacing: 3) {
            if part != .bottom { top }
            if part != .top { bottom }
        }
        .frame(maxWidth: .infinity)
        .sheet(isPresented: $showPoster) {
            PosterSheet()
        }
    }

    @ViewBuilder
    private var top: some View {
            Button {
                showPoster = true
            } label: {
                Image(Art.banner(store.league))
                    .resizable()
                    .aspectRatio(2.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.goldDark, lineWidth: 1.5)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Art.hasWall && store.league.isUS
                ? "Jerry, Gemini, Grok and Claude in business suits over the New York skyline, under the title Bots vs. Wall Street. Show the full poster"
                : "Jerry, Gemini, Grok and Claude in business suits over the Toronto skyline, under the title Bots vs. Bay Street. Show the full poster")

            Text(store.league.appTitle)
                .font(Theme.serif(26))
                .foregroundColor(Theme.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 2)
            Text("The Trading Game")
                .font(Theme.serifItalic(18))
                .foregroundColor(Theme.cream)
    }

    /// "ROUND 1 · TRADING DAY 3 OF 10". On Wall Street it is that game's own round on the US calendar
    /// ("ROUND 1 · STARTS TUE DEC 29" until then), even before its file exists.
    private var roundLine: String {
        let r: RoundInfo
        if store.league == .wall {
            r = store.game.isWallStreet ? store.game.round : RoundInfo.wallStreet(json: nil)
        } else {
            r = store.game.round
        }
        return r.name.uppercased() + " · " + r.dayLine.uppercased()
    }

    @ViewBuilder
    private var bottom: some View {
            Text(roundLine)
                .font(Theme.serif(12, weight: .heavy))
                .tracking(2)
                .foregroundColor(Theme.goldTrim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            HStack(spacing: 8) {
                Circle()
                    .fill(store.lastError == nil ? Theme.gold : Theme.amber)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(store.updatedLine)
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.muted)
                Spacer(minLength: 4)
                Button {
                    NotificationRouter.shared.showOilNews = true
                } label: {
                    Image(systemName: "newspaper.fill")
                        .font(Theme.book(.body, .semibold))
                        .foregroundColor(Theme.gold)
                }
                .frame(width: 40, height: 34)
                .accessibilityLabel("News")
                Button {
                    Task { await alerts.toggle() }
                } label: {
                    Image(systemName: alerts.isOn ? "bell.fill" : "bell.slash")
                        .font(Theme.book(.body, .semibold))
                        .foregroundColor(alerts.isOn ? Theme.gold : Theme.muted)
                }
                .frame(width: 44, height: 34)
                .accessibilityLabel(alerts.isOn ? "Trade alerts on. Turn off" : "Trade alerts off. Turn on")
                Button {
                    NotificationRouter.shared.showSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(Theme.book(.body, .semibold))
                        .foregroundColor(Theme.gold)
                }
                .frame(width: 44, height: 44)
                .accessibilityLabel("Settings")
                Button {
                    Task { await store.refresh() }
                } label: {
                    if store.isLoading {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(Theme.book(.body, .semibold))
                            .foregroundColor(Theme.gold)
                    }
                }
                .frame(width: 44, height: 34)
                .disabled(store.isLoading)
                .accessibilityLabel("Refresh")
            }
            Text(scheduleLine)
                .font(Theme.book(.caption))
                .foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
    }
}

/// The full poster, shown when the banner is tapped.
struct PosterSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                Image(Art.poster(League.current))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .accessibilityLabel(Art.poster(League.current) == "PosterWall"
                        ? "Bots vs. Wall Street poster: Jerry, Gemini, Grok and Claude in suits over the New York skyline."
                        : "Bots vs. Bay Street poster: Jerry, Gemini, Grok and Claude in suits in a Bay Street trading office, with the CN Tower at sunset behind them.")
                    .padding(.top, 48)
                    .readable(600)
            }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(Theme.book(.title))
                    .foregroundColor(Theme.gold)
            }
            .padding(12)
            .accessibilityLabel("Close")
        }
        .preferredColorScheme(Theme.colorScheme)
    }
}

// MARK: - News (Oil | Markets)

/// "News" link card for the Scoreboard, so the page is easy to find.
struct OilNewsLink: View {
    var body: some View {
        Button {
            NotificationRouter.shared.showOilNews = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "newspaper.fill")
                    .font(.title3)
                    .foregroundColor(Theme.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text("News: Oil and Markets")
                        .font(Theme.serif(18))
                        .foregroundColor(Theme.gold)
                    Text("Breaking headlines, oil inventory reports, economic data and the 9 AM briefs. The bots see the same news.")
                        .font(Theme.book(.footnote))
                        .foregroundColor(Theme.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").foregroundColor(Theme.gold)
            }
            .card()
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the news page")
    }
}

/// The news page, Oil | Markets: the 9 AM brief, the calendar and breaking headlines.
struct OilNewsSheet: View {
    enum NewsSection: String, CaseIterable { case oil = "Oil", markets = "Markets" }
    @Environment(\.dismiss) private var dismiss
    @AppStorage("newsSection") private var sectionRaw = NewsSection.oil.rawValue
    @State private var oilNews: OilNews?
    @State private var marketNews: OilNews?
    @State private var loading = true
    private var section: NewsSection { NewsSection(rawValue: sectionRaw) ?? .oil }
    private var news: OilNews? { section == .oil ? oilNews : marketNews }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("News")
                    .font(Theme.serif(22))
                    .foregroundColor(Theme.gold)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(Theme.book(.title))
                        .foregroundColor(Theme.gold)
                }
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Close news")
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .background(Theme.bgTop)
            sectionSwitch
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Theme.bgTop)
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        content
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                    .readable()
                }
                .refreshable { await load() }
            }
        }
        .modifier(AppTextSize())
        .preferredColorScheme(Theme.colorScheme)
        .task { await load() }
    }

    private func load() async {
        loading = true
        async let o = GameFeed.fetchOilNews()
        async let m = GameFeed.fetchMarketNews()
        oilNews = await o
        marketNews = await m
        loading = false
    }

    private var sectionSwitch: some View {
        HStack(spacing: 0) {
            ForEach(NewsSection.allCases, id: \.self) { s in
                let on = section == s
                Button { sectionRaw = s.rawValue } label: {
                    Text(s.rawValue)
                        .font(Theme.book(.subheadline, on ? .bold : .regular))
                        .foregroundColor(on ? Theme.ink : Theme.cream)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(on ? Theme.gold : Color.clear))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(s.rawValue + " news")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.inset))
        .overlay(Capsule().stroke(Theme.goldTrim, lineWidth: 1))
        .frame(maxWidth: 360)
    }

    @ViewBuilder
    private var content: some View {
        Note(section == .oil ? "The same oil news every bot reads before it trades, so it's a fair game. Pull down to refresh." : "The same market news every bot reads before it trades: economic data, the 9 AM market brief and breaking headlines. Pull down to refresh.")
        if let n = news {
            if !n.updated.isEmpty {
                Text("Updated " + Fmt.when(n.updated) + " ET")
                    .font(Theme.book(.footnote)).foregroundColor(Theme.muted)
            }
            if section == .markets { IndexTicker(us: League.current.isUS) }
            if !n.prices.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(section == .oil ? "Oil prices" : "Markets").font(Theme.serif(18)).foregroundColor(Theme.gold)
                    ForEach(n.prices) { p in
                        HStack(alignment: .firstTextBaseline) {
                            Text(p.name).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                            Spacer(minLength: 6)
                            if let v = p.price {
                                Text(String(format: section == .oil ? "US$%.2f" : (v < 5 ? "%.4f" : "%.2f"), v)).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.text)
                            }
                            if let c = p.change {
                                Text(String(format: "%+.1f%%", c)).font(Theme.book(.footnote))
                                    .foregroundColor(c > 0 ? Theme.green : c < 0 ? Theme.red : Theme.muted)
                            }
                        }
                    }
                    if let t = n.prices.first?.asOf, !t.isEmpty {
                        Text("As of " + Fmt.when(t) + (section == .oil ? " ET (delayed futures)" : " ET (delayed)")).font(Theme.book(.caption)).foregroundColor(Theme.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
            if !n.brief.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text((section == .oil ? "Morning oil brief" : "Morning market brief") + (n.briefTime.isEmpty ? "" : " · " + Fmt.when(n.briefTime)))
                        .font(Theme.serif(18)).foregroundColor(Theme.gold)
                    Text(n.brief)
                        .font(Theme.book(.subheadline)).foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
            if !n.calendar.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(section == .oil ? "Oil calendar" : "Economic calendar").font(Theme.serif(18)).foregroundColor(Theme.gold)
                    ForEach(n.calendar) { e in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.event).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                            if !e.time.isEmpty || !e.status.isEmpty {
                                Text([e.time.isEmpty ? "" : Fmt.when(e.time) + " ET", e.status].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(Theme.book(.caption)).foregroundColor(Theme.muted)
                            }
                            let nums = [("Actual", e.actual), ("Expected", e.expected), ("Previous", e.previous)].filter { !$0.1.isEmpty }
                            if !nums.isEmpty {
                                Text(nums.map { $0.0 + " " + $0.1 }.joined(separator: " · "))
                                    .font(Theme.book(.footnote)).foregroundColor(Theme.text)
                            }
                            if !e.note.isEmpty {
                                Text(e.note).font(Theme.book(.footnote)).foregroundColor(Theme.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.bottom, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(section == .oil ? "Breaking oil news" : "Breaking market news").font(Theme.serif(18)).foregroundColor(Theme.gold)
                if n.headlines.isEmpty {
                    Text(section == .oil ? "No oil headlines yet today." : "No market headlines yet today.").font(Theme.book(.subheadline)).foregroundColor(Theme.muted)
                }
                ForEach(n.headlines) { h in
                    VStack(alignment: .leading, spacing: 2) {
                        if let url = URL(string: h.url), !h.url.isEmpty {
                            Link(destination: url) {
                                Text(h.title).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                                    .multilineTextAlignment(.leading)
                            }
                        } else {
                            Text(h.title).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                        }
                        Text([h.time.isEmpty ? "" : Fmt.when(h.time) + " ET", h.source].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(Theme.book(.caption)).foregroundColor(Theme.muted)
                        if !h.note.isEmpty {
                            Text(h.note).font(Theme.book(.footnote)).foregroundColor(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.bottom, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        } else if loading {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
        } else {
            Text(section == .oil ? "The oil news feed isn't up yet. Check back soon." : "The market news feed isn't up yet. Check back soon.")
                .font(Theme.book(.subheadline)).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
        }
    }
}

/// The poster art for each game. Wall Street uses "BannerWall"/"PosterWall" once those images are in the
/// asset catalog; until then every game shows the Bay Street poster.
enum Art {
    static let hasWall = UIImage(named: "BannerWall") != nil
    static func banner(_ league: League) -> String { league.isUS && hasWall ? "BannerWall" : "Banner" }
    static func poster(_ league: League) -> String {
        league.isUS && UIImage(named: "PosterWall") != nil ? "PosterWall" : "Poster"
    }
}
