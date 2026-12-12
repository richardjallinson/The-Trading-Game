import Foundation
import SwiftUI

/// Where the game publishes its numbers. The file is rebuilt from the contest's tracker
/// after every trade, price check and evening report.
enum Site {
    static let game = GameFeed.url
    static let repo = "https://github.com/richardjallinson/The-Trading-Game"
    static let web = "https://richardjallinson.github.io/The-Trading-Game/"
    static let privacy = "https://richardjallinson.github.io/The-Trading-Game/privacy.html"
    /// The name of this build, shown in the Rules tab.
    static let buildName = "v1C"
}

/// Downloads data/game.json, keeps the last good copy for offline use,
/// and hands the values to the screens. It never calculates or changes a score.
@MainActor
final class DataStore: ObservableObject {
    @Published var game = GameData()
    @Published var isLoading = false
    @Published var lastError: String?
    @Published var lastChecked: Date?
    @Published var hasLoadedOnce = false
    @Published var rounds = RoundsFile()

    init() {
        if let g = GameFeed.cached() { game = g }
    }

    /// Reloads only if the last check is more than two minutes old.
    func refreshIfStale() async {
        if let last = lastChecked, Date().timeIntervalSince(last) < 120 { return }
        await refresh()
    }

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false; hasLoadedOnce = true; lastChecked = Date() }
        if let r = await GameFeed.fetchRounds() { rounds = r }
        switch await GameFeed.fetch() {
        case .success(let g):
            game = g
            lastError = nil
            // The person is looking at the app, so new trades count as seen: no alert for them later.
            _ = Alerts.news(in: g)
            Alerts.reloadWidgets()
        case .failure(.http(let code)):
            lastError = "The scores couldn't be loaded (error \(code)). Showing the last saved copy."
        case .failure(.unreadable):
            lastError = "The scores file couldn't be read. Showing the last saved copy."
        case .failure(.offline):
            lastError = "No connection. Showing the last saved copy."
        }
    }

    /// "Updated Dec 11, 5:02 PM ET" from the file's own refresh time.
    var updatedLine: String {
        game.updated.isEmpty ? "Waiting for the first update" : "Updated " + Fmt.when(game.updated) + " ET"
    }
}
