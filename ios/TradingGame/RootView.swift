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

    init() {
        // "-startTab" on launch (screenshots) wins; otherwise the tab chosen in Settings.
        let start = UserDefaults.standard.string(forKey: "startTab")
            ?? UserDefaults.standard.string(forKey: DisplayPrefsKeys.openTab) ?? "scoreboard"
        startOnLessons = start == "lessons"
        // Settings is no longer a tab: "rules" opens the Scoreboard with Settings on top.
        if start == "rules" { NotificationRouter.shared.showSettings = true }
        _selection = State(initialValue: start == "lessons" ? "trades" : (start == "rules" ? "scoreboard" : start))
    }

    private let timer = Timer.publish(every: 300, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $selection) {
            ScoreboardTab()
                .modifier(TabBarBacking())
                .tabItem { Label("Scoreboard", systemImage: "trophy") }
                .tag("scoreboard")
            HoldingsTab()
                .modifier(TabBarBacking())
                .tabItem { Label("Holdings", systemImage: "briefcase") }
                .tag("holdings")
            LogTab(startOnLessons: startOnLessons)
                .modifier(TabBarBacking())
                .tabItem { Label("Trades", systemImage: "list.bullet.rectangle") }
                .tag("trades")
            RadarTab()
                .modifier(TabBarBacking())
                .tabItem { Label("Radar", systemImage: "scope") }
                .tag("radar")
            RecordsTab()
                .modifier(TabBarBacking())
                .tabItem { Label("Records", systemImage: "trophy.circle") }
                .tag("records")
        }
        .sheet(isPresented: $router.showSettings) {
            SettingsSheet()
                .environmentObject(store)
                .environmentObject(alerts)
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
            if phase == .active {
                Task {
                    await store.refreshIfStale()
                    await alerts.recheck()
                }
            }
        }
        .onReceive(router.$requestedTab) { tab in
            if let tab {
                if tab == "rules" { router.showSettings = true } else { selection = tab }
                router.requestedTab = nil
            }
        }
        .onReceive(timer) { _ in
            if scenePhase == .active { Task { await store.refresh() } }
        }
    }
}

/// Navy scrolling page used by every tab, with pull to refresh.
struct GamePage<Content: View>: View {
    @EnvironmentObject var store: DataStore
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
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
