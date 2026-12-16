import SwiftUI

/// The face-off banner (tap for the full poster), the title, and the "updated" line with a refresh button.
struct HeaderView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var alerts: AlertSettings
    @State private var showPoster = false

    /// Small note under the Updated line so people know when numbers change.
    private var scheduleLine: String {
        let lastScan = Fmt.todayET() == "2026-12-24" ? "12:45 PM" : "3:45 PM"
        return "Prices refresh every 15 min in market hours (quotes about 15 min delayed). Bots scan and trade at :45 each hour, 9:45 AM to " + lastScan + " ET."
    }

    var body: some View {
        VStack(spacing: 3) {
            Button {
                showPoster = true
            } label: {
                Image("Banner")
                    .resizable()
                    .aspectRatio(2.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.goldDark, lineWidth: 1.5)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Jerry, Gemini, Grok and Claude in business suits over the Toronto skyline, under the title Bots vs. Bay Street. Show the full poster")

            Text("Bots vs. Bay Street")
                .font(Theme.serif(26))
                .foregroundColor(Theme.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 2)
            Text("The Trading Game")
                .font(Theme.serifItalic(18))
                .foregroundColor(Theme.cream)
            Text(store.game.round.name.uppercased() + " · " + store.game.round.dayLine.uppercased())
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
                    Image(systemName: "drop.fill")
                        .font(Theme.book(.body, .semibold))
                        .foregroundColor(Theme.gold)
                }
                .frame(width: 40, height: 34)
                .accessibilityLabel("Oil news")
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
        .frame(maxWidth: .infinity)
        .sheet(isPresented: $showPoster) {
            PosterSheet()
        }
    }
}

/// The full poster, shown when the banner is tapped.
struct PosterSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                Image("Poster")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .accessibilityLabel("Bots vs. Bay Street poster: Jerry, Gemini, Grok and Claude in suits in a Bay Street trading office, with the CN Tower at sunset behind them.")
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

// MARK: - Oil news

/// "Oil news" link card for the Scoreboard, so the page is easy to find.
struct OilNewsLink: View {
    var body: some View {
        Button {
            NotificationRouter.shared.showOilNews = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "drop.fill")
                    .font(.title3)
                    .foregroundColor(Theme.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Oil news")
                        .font(Theme.serif(18))
                        .foregroundColor(Theme.gold)
                    Text("Breaking headlines, inventory reports and the 9 AM oil brief. The bots see the same news.")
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
        .accessibilityHint("Opens the oil news page")
    }
}

/// The oil news page: the 9 AM brief, the inventory calendar and breaking headlines.
struct OilNewsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var news: OilNews?
    @State private var loading = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Oil news")
                    .font(Theme.serif(22))
                    .foregroundColor(Theme.gold)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(Theme.book(.title))
                        .foregroundColor(Theme.gold)
                }
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Close oil news")
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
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
        news = await GameFeed.fetchOilNews()
        loading = false
    }

    @ViewBuilder
    private var content: some View {
        Note("The same oil news every bot reads before it trades, so it's a fair game. Pull down to refresh.")
        if let n = news {
            if !n.updated.isEmpty {
                Text("Updated " + Fmt.when(n.updated) + " ET")
                    .font(Theme.book(.footnote)).foregroundColor(Theme.muted)
            }
            if !n.prices.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Oil prices").font(Theme.serif(18)).foregroundColor(Theme.gold)
                    ForEach(n.prices) { p in
                        HStack(alignment: .firstTextBaseline) {
                            Text(p.name).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                            Spacer(minLength: 6)
                            if let v = p.price {
                                Text(String(format: "US$%.2f", v)).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.text)
                            }
                            if let c = p.change {
                                Text(String(format: "%+.1f%%", c)).font(Theme.book(.footnote))
                                    .foregroundColor(c > 0 ? Theme.green : c < 0 ? Theme.red : Theme.muted)
                            }
                        }
                    }
                    if let t = n.prices.first?.asOf, !t.isEmpty {
                        Text("As of " + Fmt.when(t) + " ET (delayed futures)").font(Theme.book(.caption)).foregroundColor(Theme.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
            if !n.brief.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Morning oil brief" + (n.briefTime.isEmpty ? "" : " · " + Fmt.when(n.briefTime)))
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
                    Text("Oil calendar").font(Theme.serif(18)).foregroundColor(Theme.gold)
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
                Text("Breaking oil news").font(Theme.serif(18)).foregroundColor(Theme.gold)
                if n.headlines.isEmpty {
                    Text("No oil headlines yet today.").font(Theme.book(.subheadline)).foregroundColor(Theme.muted)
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
            Text("The oil news feed isn't up yet. Check back soon.")
                .font(Theme.book(.subheadline)).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
        }
    }
}
