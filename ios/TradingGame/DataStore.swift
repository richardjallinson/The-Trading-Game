import Foundation
import SwiftUI

/// Where the game publishes its numbers. The file is rebuilt from the contest's tracker
/// after every trade, price check and evening report.
enum Site {
    static let game = "https://raw.githubusercontent.com/richardjallinson/The-Trading-Game/main/data/game.json"
    static let repo = "https://github.com/richardjallinson/The-Trading-Game"
    static let web = "https://richardjallinson.github.io/The-Trading-Game/"
    /// The name of this build, shown in the Rules tab.
    static let buildName = "v1A"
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

    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c)
    }()

    private var cacheURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("game.json")
    }

    init() {
        if let url = cacheURL, let data = try? Data(contentsOf: url), let g = GameData(data: data) {
            game = g
        }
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
        guard var parts = URLComponents(string: Site.game) else { return }
        // A changing query value stops a server or phone cache from returning an old copy.
        parts.queryItems = [URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))]
        guard let url = parts.url else { return }
        do {
            let (data, response) = try await session.data(from: url)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                lastError = "The scores couldn't be loaded (error \(http.statusCode)). Showing the last saved copy."
                return
            }
            guard let g = GameData(data: data) else {
                lastError = "The scores file couldn't be read. Showing the last saved copy."
                return
            }
            game = g
            lastError = nil
            if let cache = cacheURL { try? data.write(to: cache, options: .atomic) }
        } catch {
            lastError = "No connection. Showing the last saved copy."
        }
    }

    /// "Updated Dec 11, 5:02 PM ET" from the file's own refresh time.
    var updatedLine: String {
        game.updated.isEmpty ? "Waiting for the first update" : "Updated " + Fmt.when(game.updated) + " ET"
    }
}
