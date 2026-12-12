import SwiftUI
import UIKit
import UserNotifications

@main
struct TradingGameApp: App {
    @StateObject private var store = DataStore()
    @StateObject private var alerts = AlertSettings()
    @ObservedObject private var router = NotificationRouter.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared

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

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(alerts)
                .environmentObject(router)
                .modifier(AppTextSize())
                .preferredColorScheme(.dark)
                .tint(Theme.gold)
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
