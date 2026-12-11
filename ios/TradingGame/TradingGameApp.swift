import SwiftUI
import UIKit

@main
struct TradingGameApp: App {
    @StateObject private var store = DataStore()

    init() {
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
                .preferredColorScheme(.dark)
                .tint(Theme.gold)
        }
    }
}
