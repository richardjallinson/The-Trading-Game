import Foundation
import SwiftUI

/// Where the game publishes its numbers. The file is rebuilt from the contest's tracker
/// after every trade, price check and evening report.
enum Site {
    static let game = GameFeed.url
    static let repo = "https://github.com/richardjallinson/The-Trading-Game"
    static let web = "https://richardjallinson.github.io/The-Trading-Game/"
    static let privacy = "https://richardjallinson.github.io/The-Trading-Game/privacy.html"
    static let support = "https://richardjallinson.github.io/The-Trading-Game/support.html"
    static let supportEmail = "richardjallinson@gmail.com"
    /// The name of this build, shown in the Rules tab.
    static let buildName = "v4J"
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
    /// Regular or Leveraged (remembered between launches).
    @Published private(set) var league: League = League.current
    /// True when the Leveraged file isn't published yet.
    @Published var leagueNotStarted = false

    init() {
        if let g = GameFeed.cached(league) { game = g }
    }

    /// Flip the whole app to the other game.
    func setLeague(_ l: League) {
        guard l != league else { return }
        league = l
        UserDefaults.standard.set(l.rawValue, forKey: League.key)
        game = GameFeed.cached(l) ?? GameData()
        leagueNotStarted = false
        lastChecked = nil
        Task { await refresh() }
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
        Task { await IndexFeed.shared.load() }
        var wanted = league
        var result = await GameFeed.fetch(wanted)
        // Switched games while loading: load the game that's showing now instead of leaving it empty.
        while wanted != league {
            wanted = league
            result = await GameFeed.fetch(wanted)
        }
        switch result {
        case .success(let g):
            game = g
            lastError = nil
            leagueNotStarted = false
            if wanted == .regular {
                // The person is looking at the app, so new trades count as seen: no alert for them later.
                _ = Alerts.news(in: g)
                Alerts.reloadWidgets()
            }
        case .failure(.http(404)) where wanted != .regular:
            leagueNotStarted = true
            lastError = nil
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
