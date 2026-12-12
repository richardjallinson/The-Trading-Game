import Foundation

/// Downloads data/game.json and keeps the last good copy on the phone.
/// Shared by the app, its background check and the Home Screen widget.
enum GameFeed {
    static let url = "https://raw.githubusercontent.com/richardjallinson/The-Trading-Game/main/data/game.json"

    enum Failure: Error {
        case http(Int)
        case unreadable
        case offline
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c)
    }()

    private static var cacheURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("game.json")
    }

    /// The last copy that downloaded and read correctly, if any.
    static func cached() -> GameData? {
        guard let url = cacheURL, let data = try? Data(contentsOf: url) else { return nil }
        return GameData(data: data)
    }

    /// Fetches the newest numbers and saves them for offline use.
    static func fetch() async -> Result<GameData, Failure> {
        guard var parts = URLComponents(string: url) else { return .failure(.unreadable) }
        // A changing query value stops a server or phone cache from returning an old copy.
        parts.queryItems = [URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))]
        guard let full = parts.url else { return .failure(.unreadable) }
        do {
            let (data, response) = try await session.data(from: full)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                return .failure(.http(http.statusCode))
            }
            guard let game = GameData(data: data) else { return .failure(.unreadable) }
            if let cache = cacheURL { try? data.write(to: cache, options: .atomic) }
            return .success(game)
        } catch {
            return .failure(.offline)
        }
    }
}

extension String {
    /// "Jerry (ChatGPT)" -> "Jerry".
    var shortPlayerName: String {
        replacingOccurrences(of: #"\s*\(.*\)\s*$"#, with: "", options: .regularExpression)
    }
}
