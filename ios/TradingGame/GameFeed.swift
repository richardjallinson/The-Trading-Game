import Foundation

/// Downloads data/game.json and keeps the last good copy on the phone.
/// Shared by the app, its background check and the Home Screen widget.
enum GameFeed {
    static let base = "https://raw.githubusercontent.com/richardjallinson/The-Trading-Game/main/"
    static let url = base + "data/game.json"
    static let roundsURL = base + "data/rounds.json"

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
        switch await download(url) {
        case .success(let data):
            guard let game = GameData(data: data) else { return .failure(.unreadable) }
            if let cache = cacheURL { try? data.write(to: cache, options: .atomic) }
            return .success(game)
        case .failure(let f):
            return .failure(f)
        }
    }

    /// The Hall of Fame file (data/rounds.json). Nil until it exists.
    static func fetchRounds() async -> RoundsFile? {
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("rounds.json")
        if case .success(let data) = await download(roundsURL), let r = RoundsFile(data: data) {
            if let cache { try? data.write(to: cache, options: .atomic) }
            return r
        }
        if let cache, let data = try? Data(contentsOf: cache) { return RoundsFile(data: data) }
        return nil
    }

    /// A finished round's frozen numbers, e.g. "data/rounds/round-1.json".
    static func fetchArchive(_ path: String) async -> GameData? {
        guard !path.isEmpty, case .success(let data) = await download(base + path) else { return nil }
        return GameData(data: data)
    }

    private static func download(_ address: String) async -> Result<Data, Failure> {
        guard var parts = URLComponents(string: address) else { return .failure(.unreadable) }
        // A changing query value stops a server or phone cache from returning an old copy.
        parts.queryItems = [URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))]
        guard let full = parts.url else { return .failure(.unreadable) }
        do {
            let (data, response) = try await session.data(from: full)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                return .failure(.http(http.statusCode))
            }
            return .success(data)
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
