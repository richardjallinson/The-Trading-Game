import SwiftUI
import UIKit
import UserNotifications

@main
struct TradingGameApp: App {
    @StateObject private var store = DataStore()
    @StateObject private var alerts = AlertSettings()
    @ObservedObject private var router = NotificationRouter.shared
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Palette.key) private var appearance = "bay"

    init() {
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        // Every launch opens the Regular game (person's ask, Dec 17); "-startTab" screenshots keep their own choice.
        if UserDefaults.standard.string(forKey: "startTab") == nil {
            UserDefaults.standard.set(League.regular.rawValue, forKey: League.key)
        }

        Theme.applyUIKit()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(alerts)
                .environmentObject(router)
                .modifier(AppTextSize())
                .preferredColorScheme(Theme.colorScheme)
                .tint(Theme.gold)
                // Changing the look rebuilds every screen in the new colours and fonts.
                .id(appearance)
                .onChange(of: appearance) { _ in Theme.applyUIKit() }
                .task { await AppIconChoice.autoPickOnce() }
        }
        .onChange(of: scenePhase) { phase in
            // Each time the app goes to the background, ask iOS for the next check.
            if phase == .background && Alerts.isEnabled { Alerts.scheduleBackgroundCheck() }
        }
        .backgroundTask(.appRefresh(Alerts.refreshTaskID)) {
            await Alerts.backgroundCheck()
        }
    }
}

extension Theme {
    /// Tab bar and navigation bar colours for the current look.
    static func applyUIKit() {
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(Theme.bar)
        let normal = UIColor(Theme.muted)
        tab.stackedLayoutAppearance.normal.iconColor = normal
        tab.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: normal]
        tab.inlineLayoutAppearance.normal.iconColor = normal
        tab.inlineLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: normal]
        tab.compactInlineLayoutAppearance.normal.iconColor = normal
        tab.compactInlineLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: normal]
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor(Theme.bar)
        nav.titleTextAttributes = [.foregroundColor: UIColor(Theme.gold)]
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor(Theme.gold)]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
    }
}
