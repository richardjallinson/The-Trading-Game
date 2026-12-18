import Foundation

/// Which game the app shows: the regular $10,000 game, or the Leveraged one
/// (2x leveraged/inverse TSX ETFs only). Chosen with the switch at the top of every page.
enum League: String, CaseIterable {
    // Switch order (person's choice, Dec 18): Wall Street | Bay Street | Leveraged. Raw values stay as saved.
    case wall, regular, leveraged
    static let key = "league"
    var title: String {
        switch self {
        case .regular: return "Bay Street"
        case .leveraged: return "Leveraged"
        case .wall: return "Wall Street"
        }
    }
    /// Shown while this game's file isn't published yet.
    var notStartedText: String {
        switch self {
        case .regular: return ""
        case .leveraged: return "The Leveraged game starts Tue Dec 15. Each bot has a separate $10,000 for 2x leveraged and inverse TSX ETFs only. Scores appear after the first trades."
        case .wall: return "Bots vs. Wall Street starts Tue Dec 29. Every bot and the human player get US$10,000 to trade NYSE and Nasdaq stocks, by the same rules, against the S&P 500. Scores appear after the first trades."
        }
    }
    /// Bots vs. Wall Street (US stocks, US$, S&P 500 benchmark).
    var isUS: Bool { self == .wall }
    /// The benchmark index's short name in labels ("vs TSX", "The TSX is …").
    var indexShort: String { isUS ? "S&P 500" : "TSX" }
    /// The game's title in the header.
    var appTitle: String { isUS ? "Bots vs. Wall Street" : "Bots vs. Bay Street" }
    static var current: League {
        League(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .regular
    }
}

/// Downloads data/game.json and keeps the last good copy on the phone.
/// Shared by the app, its background check and the Home Screen widget.
enum GameFeed {
    static let base = "https://raw.githubusercontent.com/richardjallinson/The-Trading-Game/main/"
    static let url = base + "data/game.json"
    static let roundsURL = base + "data/rounds.json"
    /// The second game (Leveraged): same shape as game.json.
    static let leveragedPath = "data/leveraged/game.json"
    /// Bots vs. Wall Street: same shape as game.json, amounts in US$.
    static let wallPath = "data/wallstreet/game.json"
    /// Oil news for everyone (headlines, inventory calendar, 9 AM oil brief).
    static let oilNewsURL = base + "data/oil-news.json"
    /// Market news for everyone (economic calendar, 9 AM market brief, headlines).
    static let marketNewsURL = base + "data/market-news.json"

    static func url(for league: League) -> String {
        switch league {
        case .regular: return url
        case .leveraged: return base + leveragedPath
        case .wall: return base + wallPath
        }
    }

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

    private static func cacheURL(_ league: League = .regular) -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(league == .regular ? "game.json" : "game-\(league.rawValue).json")
    }

    /// The last copy that downloaded and read correctly, if any.
    static func cached(_ league: League = .regular) -> GameData? {
        guard let url = cacheURL(league), let data = try? Data(contentsOf: url) else { return nil }
        return GameData(data: data)
    }

    /// Fetches the newest numbers and saves them for offline use.
    static func fetch(_ league: League = .regular) async -> Result<GameData, Failure> {
        switch await download(url(for: league)) {
        case .success(let data):
            guard let game = GameData(data: data) else { return .failure(.unreadable) }
            if let cache = cacheURL(league) { try? data.write(to: cache, options: .atomic) }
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

    /// The shared oil news feed (nil when it isn't published or can't be reached).
    /// The index ticker (S&P/TSX, TSX 60, Dow, S&P 500): data/indices.json.
    static let indicesURL = base + "data/indices.json"
    /// The raw indices.json (fresh, else the cached copy), for the Canadian and US rows.
    static func fetchIndicesData() async -> Data? {
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("indices.json")
        if case .success(let data) = await download(indicesURL), let list = IndexQuote.parse(data), !list.isEmpty {
            if let cache { try? data.write(to: cache, options: .atomic) }
            return data
        }
        if let cache, let data = try? Data(contentsOf: cache) { return data }
        return nil
    }

    static func fetchIndices() async -> [IndexQuote]? {
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("indices.json")
        if case .success(let data) = await download(indicesURL), let list = IndexQuote.parse(data), !list.isEmpty {
            if let cache { try? data.write(to: cache, options: .atomic) }
            return list
        }
        if let cache, let data = try? Data(contentsOf: cache) { return IndexQuote.parse(data) }
        return nil
    }

    static func fetchOilNews() async -> OilNews? { await fetchNews(oilNewsURL, cacheName: "oil-news.json", oil: true) }
    /// The shared market news feed (nil when it isn't published or can't be reached).
    static func fetchMarketNews() async -> OilNews? { await fetchNews(marketNewsURL, cacheName: "market-news.json", oil: false) }

    private static func fetchNews(_ address: String, cacheName: String, oil: Bool) async -> OilNews? {
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent(cacheName)
        if case .success(let data) = await download(address), let n = OilNews(data: data, oil: oil) {
            if let cache { try? data.write(to: cache, options: .atomic) }
            return n
        }
        if let cache, let data = try? Data(contentsOf: cache) { return OilNews(data: data, oil: oil) }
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
