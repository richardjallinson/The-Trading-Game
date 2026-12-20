import SwiftUI
import Combine
import UIKit

/// On iPhone, a solid navy band behind the tab bar so content doesn't show through it,
/// and another behind the status bar so the clock never sits on top of text.
/// (Same as Prophecy Scanner.)
struct TabBarBacking: ViewModifier {
    func body(content: Content) -> some View {
        if UIDevice.current.userInterfaceIdiom == .phone {
            content
            .overlay(alignment: .top) {
                // A zero-height strip at the top whose navy fill stretches up behind the status bar.
                Color.clear
                    .frame(height: 0)
                    .background(Theme.bgTop.ignoresSafeArea(edges: .top))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .overlay {
                GeometryReader { geo in
                    let inset = geo.safeAreaInsets.bottom
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg], startPoint: .top, endPoint: .bottom)
                            .frame(height: 14)
                        Theme.bg
                            .frame(height: inset)
                    }
                    .frame(width: geo.size.width, height: geo.size.height + inset, alignment: .bottom)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        } else {
            content
        }
    }
}

/// The four tabs. Loads the scores when the app opens, when it comes back to the front,
/// and every five minutes while it's open.
struct RootView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var alerts: AlertSettings
    @EnvironmentObject var router: NotificationRouter
    @Environment(\.scenePhase) private var scenePhase
    /// "-startTab holdings" on launch opens another tab (used to take App Store screenshots).
    @State private var selection: String
    private let startOnLessons: Bool
    /// First launch shows How it works once (not when screenshots pass -startTab).
    @AppStorage("seenHowItWorks") private var seenHowItWorks = false
    @State private var showWelcome = false
    /// When the app last went to the background, and when an alert tap last picked a tab.
    @State private var backgroundAt: Date?
    @State private var alertTapAt: Date?

    init() {
        // "-startTab" on launch (screenshots) wins; otherwise always the Scoreboard.
        let start = UserDefaults.standard.string(forKey: "startTab") ?? "scoreboard"
        startOnLessons = start == "lessons"
        // Settings is no longer a tab: "rules" opens the Scoreboard with Settings on top.
        if start == "rules" { NotificationRouter.shared.showSettings = true }
        _selection = State(initialValue: start == "lessons" ? "trades" : (start == "rules" ? "scoreboard" : start))
    }

    private let timer = Timer.publish(every: 300, on: .main, in: .common).autoconnect()


    private struct TabPage: Identifiable {
        let id: String
        let title: String
        let icon: String
    }

    private let sections: [TabPage] = [
        TabPage(id: "scoreboard", title: "Scoreboard", icon: "trophy"),
        TabPage(id: "holdings", title: "Holdings", icon: "briefcase"),
        TabPage(id: "trades", title: "Trades", icon: "list.bullet.rectangle"),
        TabPage(id: "radar", title: "Radar", icon: "scope"),
        TabPage(id: "records", title: "Records", icon: "trophy.circle")
    ]

    @ViewBuilder
    private func page(_ id: String) -> some View {
        switch id {
        case "holdings": HoldingsTab()
        case "trades": LogTab(startOnLessons: startOnLessons)
        case "radar": RadarTab()
        case "records": RecordsTab()
        default: ScoreboardTab()
        }
    }

    var body: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad {
                padView
            } else {
                tabView
            }
        }
        .sheet(isPresented: $router.showSettings) {
            SettingsSheet()
                .environmentObject(store)
                .environmentObject(alerts)
        }
        .sheet(isPresented: $router.showOilNews) {
            OilNewsSheet()
        }
        .sheet(isPresented: Binding(get: { router.chatRoom != nil }, set: { if !$0 { router.chatRoom = nil } })) {
            ChatRoomSheet(wall: router.chatRoom == "wall")
        }
        .task {
            if !seenHowItWorks && UserDefaults.standard.string(forKey: "startTab") == nil && !router.showSettings {
                showWelcome = true
            }
            await store.refreshIfStale()
        }
        .sheet(isPresented: $showWelcome, onDismiss: { seenHowItWorks = true }) {
            HowItWorksSheet(firstLaunch: true)
                .environmentObject(store)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background { backgroundAt = Date() }
            if phase == .active {
                // Back after 2+ minutes away: start again on the Regular Scoreboard,
                // unless the app was opened by tapping an alert (that goes to its own page).
                if let away = backgroundAt, Date().timeIntervalSince(away) > 120,
                   router.requestedTab == nil,
                   alertTapAt.map({ Date().timeIntervalSince($0) > 10 }) ?? true {
                    selection = "scoreboard"
                    store.setLeague(.regular)
                }
                backgroundAt = nil
                Task {
                    await store.refreshIfStale()
                    await alerts.recheck()
                }
            }
        }
        .onReceive(router.$requestedLeague) { league in
            if let league {
                store.setLeague(league)
                router.requestedLeague = nil
            }
        }
        .onReceive(router.$requestedTab) { tab in
            if let tab {
                alertTapAt = Date()
                if tab == "rules" { router.showSettings = true } else { selection = tab }
                router.requestedTab = nil
            }
        }
        .onReceive(timer) { _ in
            if scenePhase == .active { Task { await store.refresh() } }
        }
    }
    private var tabView: some View {
        TabView(selection: $selection) {
            ForEach(sections) { sec in
                page(sec.id)
                    .modifier(TabBarBacking())
                    .tabItem { Label(sec.title, systemImage: sec.icon) }
                    .tag(sec.id)
            }
        }
    }

    /// iPad: the same five pages with an always-visible menu bar at the bottom, like iPhone.
    /// (Built by hand because iPadOS 18 moves a TabView's tabs to the top.)
    private var padView: some View {
        VStack(spacing: 0) {
            page(selection)
                .id(selection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 0) {
                ForEach(sections) { sec in
                    padButton(title: sec.title, icon: sec.icon, on: selection == sec.id) { selection = sec.id }
                }
                padButton(title: "Settings", icon: "gearshape.fill", on: false) { router.showSettings = true }
            }
            .padding(.top, 6)
            .padding(.bottom, 4)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
            .background(Theme.bar.ignoresSafeArea(edges: .bottom))
        }
        .background(Theme.bgTop.ignoresSafeArea())
    }

    private func padButton(title: String, icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: on ? .semibold : .regular))
                Text(title)
                    .font(Theme.book(.caption, on ? .bold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundColor(on ? Theme.gold : Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Navy scrolling page used by every tab, with pull to refresh.
struct GamePage<Content: View>: View {
    @EnvironmentObject var store: DataStore
    let content: Content
    /// Settings has no game switch (it applies to both games).
    var showsLeague = true

    init(showsLeague: Bool = true, @ViewBuilder content: () -> Content) {
        self.showsLeague = showsLeague
        self.content = content()
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if showsLeague { LeagueBlock() }
                        content
                        if let err = store.lastError {
                            Text(err)
                                .font(Theme.book(.footnote))
                                .foregroundColor(Theme.amber)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Color.clear.frame(height: 1).id("pageEnd")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .readable()
                }
                .refreshable { await store.refresh() }
                .task {
                    // "-scrollToEnd YES" on launch shows the bottom of the page (for screenshots).
                    if UserDefaults.standard.bool(forKey: "scrollToEnd") {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        withAnimation { reader.scrollTo("pageEnd", anchor: .bottom) }
                    }
                }
            }
        }
    }
}

/// Trades and Lessons share a tab: what the bots did, and what they learned from it.
struct LogTab: View {
    @State private var showLessons: Bool

    init(startOnLessons: Bool = false) {
        _showLessons = State(initialValue: startOnLessons)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $showLessons) {
                Text("Trades").tag(false)
                Text("Lessons").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .readable()
            if showLessons {
                LessonsTab()
            } else {
                TradesTab()
            }
        }
        .background(Theme.bgTop.ignoresSafeArea())
    }
}


/// "Wall Street | Bay Street | Leveraged" at the top of every page: flips every tab to that game.
struct LeagueSwitch: View {
    @EnvironmentObject var store: DataStore

    var body: some View {
        HStack(spacing: 0) {
            ForEach(League.allCases, id: \.self) { l in
                let on = store.league == l
                Button { store.setLeague(l) } label: {
                    Text(l.title)
                        .font(Theme.book(.subheadline, on ? .bold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundColor(on ? Theme.ink : Theme.cream)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(on ? Theme.gold : Color.clear))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l.title + " game")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.inset))
        .overlay(Capsule().stroke(Theme.goldTrim, lineWidth: 1))
    }
}


/// The game switch, plus the "not started yet" note when that game's file isn't out.
/// At the top of every page; the Scoreboard places it under the title, like the website.
struct LeagueBlock: View {
    @EnvironmentObject var store: DataStore

    var body: some View {
        LeagueSwitch()
        if store.leagueNotStarted {
            Text(store.league.notStartedText)
                .font(Theme.book(.subheadline))
                .foregroundColor(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .card()
        }
    }
}
