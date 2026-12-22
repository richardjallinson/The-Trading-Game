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
        // JSON true/false also arrive as NSNumber; skip those. (Checking "is Bool" would wrongly
        // skip the numbers 0 and 1 too, which made rank 1 show as #0.)
        if let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.doubleValue }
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
    /// Leveraged game only: return minus the "Hold CNDU" benchmark's ("Vs hold").
    let vsHold: Double?
    /// Short gold line under the card, e.g. "Joins Mon Dec 14".
    let note: String
    /// Optional colour for a new player, e.g. "#1DA1F2".
    let color: String
    /// C$ change in total value since the previous trading day's close ("Today"; else worked out from the race).
    var today: Double?
    /// The day "Today" belongs to ("Today date", yyyy-MM-dd; empty when the data doesn't say).
    let todayDate: String

    init(_ d: JSONDict) {
        today = J.double(d["Today"])
        todayDate = String(J.text(d["Today date"]).prefix(10))
        rank = Int(J.double(d["Rank"]) ?? 0)
        player = J.text(d["Player"])
        totalValue = J.double(d["Total value"])
        returnPct = J.double(d["Return"])
        cash = J.double(d["Cash"])
        sharesValue = J.double(d["Shares value"])
        vsTSX = J.double(d["Vs index"]) ?? J.double(d["Vs TSX"])
        vsHold = J.double(d["Vs hold"])
        note = J.text(d["Note"])
        color = J.text(d["Color"])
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
    /// "benchmark2" only: the fund held and what $10,000 in it is worth now.
    let ticker: String
    let value: Double?

    init(_ d: JSONDict) {
        index = J.text(d["Index"])
        ticker = J.text(d["Ticker"])
        value = J.double(d["Value (C$)"])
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
    /// Today's high and low (C$), when the feed has them.
    let dayHigh: Double?
    let dayLow: Double?
    /// Profit or loss against what the player paid (average cost).
    let gain: Double?
    /// What the player paid in total for these shares ("Cost").
    let cost: Double?
    /// Average price paid per share.
    var paidPerShare: Double? {
        guard let c = cost, let s = shares, s > 0 else { return nil }
        return c / s
    }

    init(_ d: JSONDict) {
        player = J.text(d["Player"])
        dayHigh = J.double(d["Day high"])
        dayLow = J.double(d["Day low"])
        cost = J.double(d["Cost"])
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
        let kind = J.text(d["Kind"])
        isBenchmark = kind == "Benchmark" || kind == "Benchmark2"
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
    /// The players game's CloudKit order this trade filled ("Order id"; empty for the bots).
    var orderID: String = ""

    init(_ d: JSONDict, index: Int) {
        orderID = J.text(d["Order id"])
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

/// One line of daily trash talk ("quotes").
struct Quote: Identifiable, Hashable {
    let id: Int
    let date: String
    let player: String
    let text: String
}

/// What a player learned ("lessons").
struct Lesson: Identifiable, Hashable {
    let id: Int
    let time: String
    let player: String
    let lesson: String
    let evidence: String
    let action: String
}

/// A fan's pick for the winner ("picks").
struct Pick: Identifiable, Hashable {
    let id: Int
    let date: String
    let fan: String
    let pick: String
}

/// "votes": the referee's copy of the in-app Pick the winner tally.
struct VoteTally: Hashable {
    var round: Int = 0
    var total: Int = 0
    var counts: [String: Int] = [:]

    init() {}

    init(_ d: JSONDict) {
        round = Int(J.double(d["Round"]) ?? 0)
        total = Int(J.double(d["Total"]) ?? 0)
        for c in J.dicts(d["Counts"]) {
            let name = J.text(c["Player"])
            if !name.isEmpty { counts[name] = Int(J.double(c["Votes"]) ?? 0) }
        }
    }
}

/// One market index on the ticker strip (data/indices.json "indices").
struct IndexQuote: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let symbol: String
    let price: Double?
    let change: Double?
    let changePct: Double?
    let asOf: String
    let chart: String
    /// Short label for the ticker strip ("TSX", "Dow"), else the name.
    var short: String = ""
    var label: String { short.isEmpty ? name : short }

    static func parse(_ data: Data, key: String = "indices") -> [IndexQuote]? {
        guard let root = J.object(data) else { return nil }
        return J.dicts(root[key]).map { d in
            IndexQuote(name: J.text(d["Name"]), symbol: J.text(d["Symbol"]), price: J.double(d["Price"]),
                       change: J.double(d["Change"]), changePct: J.double(d["Change %"]),
                       asOf: J.text(d["As of (ET)"]), chart: J.text(d["Chart"]), short: J.text(d["Short"]))
        }.filter { !$0.name.isEmpty }
    }

    /// StockCharts when the feed names a chart symbol, otherwise Yahoo Finance's page for the symbol.
    var chartURL: URL? {
        if !chart.isEmpty, let q = chart.addingPercentEncoding(withAllowedCharacters: .alphanumerics) {
            return URL(string: "https://stockcharts.com/sc3/ui/?s=" + q + "&p=D&yr=0&mn=3&dy=0")
        }
        guard !symbol.isEmpty, let q = symbol.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return URL(string: "https://finance.yahoo.com/quote/" + q)
    }
}

/// data/oil-news.json: oil headlines, the inventory calendar and the 9 AM oil brief.
/// The same feed every bot reads, so the game stays fair.
struct OilNews {
    struct Headline: Identifiable { let id: Int; let time, title, source, url, note: String }
    struct Event: Identifiable { let id: Int; let time, event, actual, expected, previous, note, status: String }
    struct Price: Identifiable { let id: Int; let name: String; let price: Double?; let change: Double?; let asOf: String }
    var updated = ""
    var prices: [Price] = []
    var briefTime = ""
    var brief = ""
    var calendar: [Event] = []
    var headlines: [Headline] = []

    /// oil: inventory numbers in millions of barrels; markets: numbers plus the row's optional "Unit".
    init?(data: Data, oil: Bool = true) {
        guard let root = J.object(data) else { return nil }
        updated = J.text(root["updated"])
        if let b = root["brief"] as? JSONDict {
            briefTime = J.text(b["Time"]); brief = J.text(b["Text"])
        } else {
            brief = J.text(root["brief"])
        }
        prices = J.dicts(root["prices"]).enumerated().map { i, d in
            Price(id: i, name: J.text(d["Name"]), price: (d["Price"] as? NSNumber)?.doubleValue,
                  change: (d["Change %"] as? NSNumber)?.doubleValue, asOf: J.text(d["As of (ET)"]))
        }.filter { !$0.name.isEmpty }
        /// Inventory numbers are millions of barrels (negative = draw).
        func barrels(_ v: Any?, unit: String = "") -> String {
            if !oil { let t = J.text(v); return t.isEmpty || unit.isEmpty || t.hasSuffix(unit) ? t : t + (unit.hasPrefix("%") ? "" : " ") + unit }
            if let n = v as? NSNumber {
                let x = n.doubleValue
                return String(format: "%.1fM bbl", x) + (x < 0 ? " (draw)" : x > 0 ? " (build)" : "")
            }
            return J.text(v)
        }
        calendar = J.dicts(root["calendar"]).enumerated().map { i, d in
            Event(id: i, time: J.text(d["Time"]), event: J.text(d["Event"]), actual: barrels(d["Actual"], unit: J.text(d["Unit"])),
                  expected: barrels(d["Expected"], unit: J.text(d["Unit"])), previous: barrels(d["Previous"], unit: J.text(d["Unit"])), note: J.text(d["Note"]),
                  status: J.text(d["Status"]))
        }
        headlines = J.dicts(root["headlines"]).enumerated().map { i, d in
            Headline(id: i, time: J.text(d["Time"]), title: J.text(d["Title"]), source: J.text(d["Source"]),
                     url: J.text(d["URL"]), note: J.text(d["Note"]))
        }.filter { !$0.title.isEmpty }
    }
}

/// Everything in data/game.json.
struct GameData {
    var updated: String = ""
    var standings: [Standing] = []
    var benchmark: Benchmark?
    /// Leveraged game only: "Hold CNDU (2x TSX 60)" ("benchmark2").
    var benchmark2: Benchmark?
    var positions: [Position] = []
    var race: [RacePoint] = []
    var trades: [Trade] = []
    var quotes: [Quote] = []
    var lessons: [Lesson] = []
    var picks: [Pick] = []
    /// In-app vote counts the referee copied from iCloud ("votes"; may be missing).
    var votes = VoteTally()
    /// What the bots are doing together and watching ("radar"; may be missing).
    var radar = Radar()
    /// The round these numbers belong to. game.json may say so under "round";
    /// otherwise it's the round that includes the last update.
    var round: RoundInfo = RoundInfo.forDay(Fmt.todayET())
    /// True for data/wallstreet/game.json (US$, NYSE calendar).
    var isWallStreet = false

    init() {}

    init?(data: Data) {
        guard let root = J.object(data) else { return nil }
        updated = J.text(root["updated"])
        standings = J.dicts(root["standings"]).map(Standing.init).filter { !$0.player.isEmpty }
        for s in standings where !s.color.isEmpty { PlayerStyle.register(s.player, hex: s.color) }
        for s in standings where s.note.lowercased().contains("human") { PlayerStyle.markHuman(s.player) }
        isWallStreet = J.text(root["game"]) == "wallstreet" || J.text(root["currency"]) == "USD"
        if isWallStreet {
            round = RoundInfo.wallStreet(json: root["round"])
        } else if let r = RoundInfo(json: root["round"]) {
            round = r
        } else {
            // Before the "round" field exists, the numbers are Round 1's (or the round of the last update).
            let day = updated.isEmpty ? Fmt.todayET() : String(updated.prefix(10))
            round = RoundInfo.forDay(day)
        }
        if let b = root["benchmark"] as? JSONDict { benchmark = Benchmark(b) }
        if let b = root["benchmark2"] as? JSONDict {
            let bm = Benchmark(b)
            benchmark2 = bm
            if !bm.ticker.isEmpty { PlayerStyle.holdTicker = bm.ticker }
        }
        positions = J.dicts(root["positions"]).map(Position.init)
        race = J.dicts(root["race"]).compactMap(RacePoint.init)
        // Today's change: from the data, or the total now minus the value at the previous close in the race.
        let todayDay = String(updated.prefix(10))
        if !todayDay.isEmpty {
            for i in standings.indices where standings[i].today == nil {
                let s = standings[i]
                guard let total = s.totalValue, let r = s.returnPct else { continue }
                let start = total / (1 + r)
                if let prev = race.filter({ $0.series == s.player && !$0.isBenchmark && $0.date < todayDay })
                    .max(by: { $0.date < $1.date }) {
                    standings[i].today = ((total - start * (1 + prev.returnPct)) * 100).rounded() / 100
                }
            }
        }
        trades = J.dicts(root["trades"]).enumerated().map { Trade($0.element, index: $0.offset) }
            .filter { !$0.player.isEmpty && !$0.action.isEmpty }
        quotes = J.dicts(root["quotes"]).enumerated().map { i, d in
            Quote(id: i, date: String(J.text(d["Date"]).prefix(10)), player: J.text(d["Player"]), text: J.text(d["Quote"]))
        }.filter { !$0.text.isEmpty }
        lessons = J.dicts(root["lessons"]).enumerated().map { i, d in
            Lesson(id: i, time: J.text(d["Time"]), player: J.text(d["Player"]), lesson: J.text(d["Lesson"]),
                   evidence: J.text(d["Evidence"]), action: J.text(d["Action"]))
        }.filter { !$0.lesson.isEmpty }
        if let r = root["radar"] as? JSONDict { radar = Radar(r) }
        if let v = root["votes"] as? JSONDict { votes = VoteTally(v) }
        picks = J.dicts(root["picks"]).enumerated().map { i, d in
            Pick(id: i, date: String(J.text(d["Date"]).prefix(10)), fan: J.text(d["Fan"]), pick: J.text(d["Pick"]))
        }.filter { !$0.fan.isEmpty && !$0.pick.isEmpty }
    }

    /// The newest trash-talk line for a player.
    func latestQuote(_ player: String) -> Quote? {
        quotes.filter { $0.player == player }.max { a, b in a.date == b.date ? a.id < b.id : a.date < b.date }
    }

    /// Each fan's latest pick.
    var latestPicks: [Pick] {
        var byFan: [String: Pick] = [:]
        for p in picks.sorted(by: { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }) { byFan[p.fan] = p }
        return byFan.values.sorted { $0.fan < $1.fan }
    }

    /// Trades, newest first.
    var tradesNewestFirst: [Trade] {
        trades.sorted { a, b in
            a.decisionTime == b.decisionTime ? a.id > b.id : a.decisionTime > b.decisionTime
        }
    }
}


/// The Radar tab's data (data/game.json "radar", written by the referee). Every list may be empty.
struct Radar {
    struct Crowd: Identifiable, Hashable {
        var id: String { ticker }
        let ticker: String, name: String, holders: [String], since: String, isNew: Bool
    }
    struct Call: Identifiable, Hashable {
        let id: Int
        let player: String, ticker: String, name: String
        let boughtAt: Double?, now: Double?, gain: Double?, gainPct: Double?, status: String, why: String
    }
    struct Watch: Identifiable, Hashable {
        let id: Int
        let player: String, ticker: String, name: String, reason: String, asOf: String
    }
    struct Hot: Identifiable, Hashable {
        var id: String { ticker }
        let ticker: String, name: String, trades: Int, buys: Int, sells: Int, players: [String]
    }

    var updated = ""
    var crowd: [Crowd] = []
    var calls: [Call] = []
    var watching: [Watch] = []
    var hot: [Hot] = []

    init() {}

    init(_ d: JSONDict) {
        updated = J.text(d["Updated"])
        let names: (Any?) -> [String] = { ($0 as? [Any])?.map { J.text($0) }.filter { !$0.isEmpty } ?? [] }
        crowd = J.dicts(d["Crowd"]).map {
            Crowd(ticker: J.text($0["Ticker"]), name: J.text($0["Name"]), holders: names($0["Holders"]),
                  since: J.text($0["Since"]), isNew: ($0["New today"] as? Bool) ?? false)
        }.filter { !$0.ticker.isEmpty }
        calls = J.dicts(d["Best calls"]).enumerated().map { i, c in
            Call(id: i, player: J.text(c["Player"]), ticker: J.text(c["Ticker"]), name: J.text(c["Name"]),
                 boughtAt: J.double(c["Bought at"]), now: J.double(c["Now"]), gain: J.double(c["Gain"]),
                 gainPct: J.double(c["Gain %"]), status: J.text(c["Status"]), why: J.text(c["Why"]))
        }.filter { !$0.ticker.isEmpty }
        watching = J.dicts(d["Watching"]).enumerated().map { i, w in
            Watch(id: i, player: J.text(w["Player"]), ticker: J.text(w["Ticker"]), name: J.text(w["Name"]),
                  reason: J.text(w["Reason"]), asOf: J.text(w["As of"]))
        }.filter { !$0.ticker.isEmpty }
        hot = J.dicts(d["Hot this week"]).map {
            Hot(ticker: J.text($0["Ticker"]), name: J.text($0["Name"]), trades: Int(J.double($0["Trades"]) ?? 0),
                buys: Int(J.double($0["Buys"]) ?? 0), sells: Int(J.double($0["Sells"]) ?? 0), players: names($0["Players"]))
        }.filter { !$0.ticker.isEmpty }
    }
}
