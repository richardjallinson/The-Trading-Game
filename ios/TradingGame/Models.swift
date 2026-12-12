import Foundation

typealias JSONDict = [String: Any]

/// Small helpers to read loosely typed JSON without crashing on a missing or odd value.
enum J {
    static func object(_ data: Data) -> JSONDict? {
        (try? JSONSerialization.jsonObject(with: data)) as? JSONDict
    }
    static func dicts(_ value: Any?) -> [JSONDict] {
        (value as? [Any])?.compactMap { $0 as? JSONDict } ?? []
    }
    static func double(_ value: Any?) -> Double? {
        if let n = value as? NSNumber, !(value is Bool) { return n.doubleValue }
        if let s = value as? String { return Double(s.replacingOccurrences(of: ",", with: "")) }
        return nil
    }
    static func text(_ value: Any?) -> String {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return ""
    }
}

/// One player's place on the scoreboard (data/game.json "standings").
struct Standing: Identifiable, Hashable {
    var id: String { player }
    let rank: Int
    let player: String
    let totalValue: Double?
    let returnPct: Double?
    let cash: Double?
    let sharesValue: Double?
    let vsTSX: Double?
    /// Short gold line under the card, e.g. "Joins Mon Dec 14".
    let note: String

    init(_ d: JSONDict) {
        rank = Int(J.double(d["Rank"]) ?? 0)
        player = J.text(d["Player"])
        totalValue = J.double(d["Total value"])
        returnPct = J.double(d["Return"])
        cash = J.double(d["Cash"])
        sharesValue = J.double(d["Shares value"])
        vsTSX = J.double(d["Vs TSX"])
        note = J.text(d["Note"])
    }
}

/// The TSX benchmark ("benchmark").
struct Benchmark: Hashable {
    let index: String
    let start: Double?
    let latest: Double?
    let asOf: String
    let returnPct: Double?
    let source: String

    init(_ d: JSONDict) {
        index = J.text(d["Index"])
        start = J.double(d["Start"])
        latest = J.double(d["Latest"])
        asOf = J.text(d["As of (ET)"])
        returnPct = J.double(d["Return"])
        source = J.text(d["Source"])
    }
}

/// One holding ("positions").
struct Position: Identifiable, Hashable {
    var id: String { player + "|" + ticker }
    let player: String
    let ticker: String
    let name: String
    let shares: Double?
    let price: Double?
    let value: Double?
    let quoteTime: String
    /// Profit or loss against what the player paid (average cost).
    let gain: Double?

    init(_ d: JSONDict) {
        player = J.text(d["Player"])
        ticker = J.text(d["Ticker"])
        name = J.text(d["Name"])
        shares = J.double(d["Shares"])
        price = J.double(d["Price"])
        value = J.double(d["Value"])
        quoteTime = J.text(d["Quote time"])
        gain = J.double(d["Gain"])
    }
}

/// One point on the race chart ("race").
struct RacePoint: Identifiable, Hashable {
    var id: String { series + "|" + date }
    let date: String      // yyyy-MM-dd
    let series: String
    let isBenchmark: Bool
    let returnPct: Double
    let isLatest: Bool

    init?(_ d: JSONDict) {
        guard let r = J.double(d["Return"]) else { return nil }
        date = String(J.text(d["Date"]).prefix(10))
        series = J.text(d["Series"])
        isBenchmark = J.text(d["Kind"]) == "Benchmark"
        returnPct = r
        isLatest = J.text(d["Point"]) == "Latest"
    }

    var day: Date { Fmt.day(date) ?? Date.distantPast }
}

/// One logged trade ("trades").
struct Trade: Identifiable, Hashable {
    let id: Int
    let player: String
    let decisionTime: String
    let company: String
    let ticker: String
    let action: String
    let shares: Double?
    let price: Double?
    let total: Double?
    let cashLeft: Double?
    let quote: String
    let notes: String

    init(_ d: JSONDict, index: Int) {
        id = index
        player = J.text(d["Player"])
        decisionTime = J.text(d["Decision time (ET)"])
        company = J.text(d["Company or ETF"])
        ticker = J.text(d["Ticker"])
        action = J.text(d["Action"])
        shares = J.double(d["Shares"])
        price = J.double(d["Price (C$)"])
        total = J.double(d["Total (C$)"])
        cashLeft = J.double(d["Cash left (C$)"])
        quote = J.text(d["Quote time and source"])
        notes = J.text(d["Notes"])
    }
}

/// Everything in data/game.json.
struct GameData {
    var updated: String = ""
    var standings: [Standing] = []
    var benchmark: Benchmark?
    var positions: [Position] = []
    var race: [RacePoint] = []
    var trades: [Trade] = []

    init() {}

    init?(data: Data) {
        guard let root = J.object(data) else { return nil }
        updated = J.text(root["updated"])
        standings = J.dicts(root["standings"]).map(Standing.init).filter { !$0.player.isEmpty }
        if let b = root["benchmark"] as? JSONDict { benchmark = Benchmark(b) }
        positions = J.dicts(root["positions"]).map(Position.init)
        race = J.dicts(root["race"]).compactMap(RacePoint.init)
        trades = J.dicts(root["trades"]).enumerated().map { Trade($0.element, index: $0.offset) }
            .filter { !$0.player.isEmpty && !$0.action.isEmpty }
    }

    /// Trades, newest first.
    var tradesNewestFirst: [Trade] {
        trades.sorted { a, b in
            a.decisionTime == b.decisionTime ? a.id > b.id : a.decisionTime > b.decisionTime
        }
    }
}
