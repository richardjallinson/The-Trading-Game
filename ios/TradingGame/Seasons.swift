import Foundation

/// Rounds ("seasons") of the game.
///
/// Each round is 10 TSX trading days. The next round starts on the very next trading day,
/// so weekends and market holidays are just gaps. Round 1 starts Fri Dec 11, 2026.
/// Round numbers and dates are worked out here from the TSX calendar, and data/game.json
/// or data/rounds.json can override them (for example after an unexpected market closure).
enum TSXCalendar {
    /// Days the Toronto Stock Exchange is closed on a weekday.
    /// 2026 is from the TMX Group holiday schedule; 2027 and 2028 follow the usual TSX pattern.
    /// data/rounds.json can add more under "holidays".
    static let builtInHolidays: Set<String> = [
        // 2026
        "2026-12-25", "2026-12-28",
        // 2027
        "2027-01-01", "2027-02-15", "2027-03-26", "2027-05-24", "2027-07-01", "2027-08-02",
        "2027-09-06", "2027-10-11", "2027-12-27", "2027-12-28",
        // 2028
        "2028-01-03", "2028-02-21", "2028-04-14", "2028-05-22", "2028-07-03", "2028-08-07",
        "2028-09-04", "2028-10-09", "2028-12-25", "2028-12-26"
    ]

    /// Extra closed days from data/rounds.json. That file is read off the main thread, so a lock guards them.
    private static let lock = NSLock()
    private static var extraHolidayDays: Set<String> = []
    static var extraHolidays: Set<String> {
        get { lock.lock(); defer { lock.unlock() }; return extraHolidayDays }
        set { lock.lock(); extraHolidayDays = newValue; lock.unlock() }
    }

    /// Days the market closes early (1 PM ET).
    static let earlyCloses: Set<String> = ["2026-12-24", "2027-12-24"]

    private static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Toronto")!
        return c
    }()

    static func isTradingDay(_ day: String) -> Bool {
        guard let d = Fmt.day(day) else { return false }
        let wd = cal.component(.weekday, from: d)
        if wd == 1 || wd == 7 { return false }
        return !builtInHolidays.contains(day) && !extraHolidays.contains(day)
    }

    /// Trading days from `start` (inclusive), `count` of them.
    static func tradingDays(from start: String, count: Int) -> [String] {
        guard var d = Fmt.day(start) else { return [] }
        var out: [String] = []
        var guardCount = 0
        while out.count < count && guardCount < 400 {
            let s = Fmt.dayString(d)
            if isTradingDay(s) { out.append(s) }
            d = cal.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86_400)
            guardCount += 1
        }
        return out
    }

    /// The trading day before `day`.
    static func previousTradingDay(_ day: String) -> String {
        guard var d = Fmt.day(day) else { return day }
        for _ in 0..<15 {
            d = cal.date(byAdding: .day, value: -1, to: d) ?? d
            let s = Fmt.dayString(d)
            if isTradingDay(s) { return s }
        }
        return day
    }

    static func nextTradingDay(after day: String) -> String {
        guard let d = Fmt.day(day), let n = cal.date(byAdding: .day, value: 1, to: d) else { return day }
        return tradingDays(from: Fmt.dayString(n), count: 1).first ?? day
    }
}

/// One round of the game.
struct RoundInfo: Hashable {
    let number: Int
    let name: String
    /// The round's trading days, yyyy-MM-dd.
    let days: [String]

    /// Round 1 was 10 trading days. Round 2 is Dec 29 to 31, 2026. From Mon Jan 4, 2027 every round
    /// is one week, Monday to Friday (fewer days in a holiday week).
    static let firstLength = 10
    static let firstStart = "2026-12-11"
    static let shortStart = "2026-12-29"
    static let shortEnd = "2026-12-31"
    static let firstWeek = "2027-01-04"

    private static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Toronto") ?? .current
        return c
    }()

    private static func add(_ days: Int, to day: String) -> String {
        guard let d = Fmt.day(day), let n = cal.date(byAdding: .day, value: days, to: d) else { return day }
        return Fmt.dayString(n)
    }

    /// The trading days from `start` to `end` (both included), on the TSX or the US calendar.
    static func span(from start: String, to end: String, us: Bool) -> [String] {
        var out: [String] = []
        var day = start
        var steps = 0
        while day <= end && steps < 60 {
            if us ? USCalendar.isTradingDay(day) : TSXCalendar.isTradingDay(day) { out.append(day) }
            day = add(1, to: day)
            steps += 1
        }
        return out
    }

    /// The Friday of the week `day` is in.
    private static func friday(of day: String) -> String {
        guard let d = Fmt.day(day) else { return day }
        let wd = cal.component(.weekday, from: d)   // Sunday = 1 ... Saturday = 7
        return add(max(6 - wd, 0), to: day)
    }

    /// Where a round that starts on `start` ends when the data doesn't say: Dec 31 for the short
    /// round, otherwise that week's Friday.
    static func defaultEnd(for start: String) -> String {
        start >= shortStart && start <= shortEnd ? shortEnd : friday(of: start)
    }

    /// The days of round n (Bay Street numbering) on the TSX or the US calendar.
    static func scheduleDays(_ n: Int, us: Bool) -> [String] {
        if n <= 1 { return us ? [] : TSXCalendar.tradingDays(from: firstStart, count: firstLength) }
        if n == 2 { return span(from: shortStart, to: shortEnd, us: us) }
        let monday = add(7 * (n - 3), to: firstWeek)
        return span(from: monday, to: add(4, to: monday), us: us)
    }

    var start: String { days.first ?? "" }
    var end: String { days.last ?? "" }
    /// Scores are measured from the close of the trading day before the round starts.
    var baseDate: String { TSXCalendar.previousTradingDay(start) }

    /// Round n, worked out from the schedule and the TSX calendar.
    static func computed(_ n: Int) -> RoundInfo {
        let n = max(n, 1)
        return RoundInfo(number: n, name: "Round \(n)", days: scheduleDays(n, us: false))
    }

    /// The round that includes `day`, or the next one to start after it.
    static func forDay(_ day: String) -> RoundInfo {
        var n = 1
        while n < 200 {
            let r = computed(n)
            if day <= r.end { return r }
            n += 1
        }
        return computed(1)
    }

    /// From game.json's optional "round" object:
    /// {"Number": 2, "Name": "Round 2", "Days": ["2026-12-29", ...]} or {"Number", "Start", "End"}.
    /// Missing parts are worked out.
    init?(json: Any?) {
        guard let d = json as? JSONDict, let n = J.double(d["Number"]).map(Int.init), n > 0 else { return nil }
        let base = RoundInfo.computed(n)
        var days = (d["Days"] as? [Any])?.map { String(J.text($0).prefix(10)) }.filter { !$0.isEmpty } ?? []
        let start = String(J.text(d["Start"]).prefix(10))
        if days.isEmpty, !start.isEmpty {
            let end = String(J.text(d["End"]).prefix(10))
            days = RoundInfo.span(from: start, to: end.isEmpty ? RoundInfo.defaultEnd(for: start) : end, us: false)
        }
        let name = J.text(d["Name"])
        self.init(number: n, name: name.isEmpty ? base.name : name, days: days.isEmpty ? base.days : days)
    }

    init(number: Int, name: String, days: [String]) {
        self.number = number
        self.name = name
        self.days = days
    }

    /// "Trading day 3 of 5", "After day 3 of 5", "Starts Mon Jan 4", "Round finished".
    var dayLine: String {
        let t = Fmt.todayET()
        let n = days.filter { $0 <= t }.count
        if n == 0 { return "Starts " + Fmt.weekdayDate(start) }
        if t > end { return "Round finished" }
        return days.contains(t) ? "Trading day \(n) of \(days.count)" : "After day \(n) of \(days.count)"
    }

    /// "Fri Dec 11 to Thu Dec 24, 2026"
    var dateRange: String {
        Fmt.weekdayDate(start) + " to " + Fmt.weekdayDate(end) + ", " + String(end.prefix(4))
    }
}

/// A finished round in the Hall of Fame (data/rounds.json "past").
struct PastRound: Identifiable, Hashable {
    var id: Int { number }
    let number: Int
    let name: String
    let start: String
    let end: String
    let winner: String
    let final: [Standing]
    let benchmarkReturn: Double?
    /// Path of the round's frozen copy of game.json, e.g. "data/rounds/round-1.json".
    let file: String

    init(_ d: JSONDict) {
        number = Int(J.double(d["Number"]) ?? 0)
        let n = J.text(d["Name"])
        name = n.isEmpty ? "Round \(number)" : n
        start = J.text(d["Start"])
        end = J.text(d["End"])
        final = J.dicts(d["Final"]).map(Standing.init).filter { !$0.player.isEmpty }
        let w = J.text(d["Winner"])
        winner = w.isEmpty ? (final.first?.player ?? "") : w
        benchmarkReturn = J.double(d["TSX return"])
        file = J.text(d["File"])
    }
}

/// data/rounds.json: the Hall of Fame and any calendar fixes.
struct RoundsFile {
    var past: [PastRound] = []
    var note: String = ""

    init() {}

    init?(data: Data) {
        guard let root = J.object(data) else { return nil }
        past = J.dicts(root["past"]).map(PastRound.init).filter { $0.number > 0 }.sorted { $0.number > $1.number }
        note = J.text(root["note"])
        let extra = (root["holidays"] as? [Any])?.map { String(J.text($0).prefix(10)) } ?? []
        TSXCalendar.extraHolidays = Set(extra.filter { !$0.isEmpty })
    }

    /// Rounds won by each player, most first.
    var titles: [(player: String, wins: Int)] {
        var count: [String: Int] = [:]
        for r in past where !r.winner.isEmpty { count[r.winner, default: 0] += 1 }
        return count.map { ($0.key, $0.value) }.sorted { $0.wins == $1.wins ? $0.player < $1.player : $0.wins > $1.wins }
    }
}

/// The NYSE / Nasdaq calendar for Bots vs. Wall Street.
/// Built-in days are from the Wall Street spec; data/indices.json "us_market" can add more.
enum USCalendar {
    static let builtInHolidays: Set<String> = [
        "2026-12-25",
        "2027-01-01", "2027-01-18", "2027-02-15", "2027-03-26", "2027-05-31", "2027-06-18",
        "2027-07-05", "2027-09-06", "2027-11-25", "2027-12-24",
        "2028-01-17", "2028-02-21", "2028-04-14", "2028-05-29", "2028-06-19", "2028-07-04",
        "2028-09-04", "2028-11-23", "2028-12-25"
    ]
    static var extraHolidays: Set<String> = []
    static let builtInEarlyCloses: Set<String> = ["2026-12-24", "2027-11-26", "2028-07-03", "2028-11-24"]
    static var extraEarlyCloses: Set<String> = []
    static var earlyCloses: Set<String> { builtInEarlyCloses.union(extraEarlyCloses) }

    private static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Toronto")!
        return c
    }()

    static func isTradingDay(_ day: String) -> Bool {
        guard let d = Fmt.day(day) else { return false }
        let wd = cal.component(.weekday, from: d)
        if wd == 1 || wd == 7 { return false }
        return !builtInHolidays.contains(day) && !extraHolidays.contains(day)
    }

    static func tradingDays(from start: String, count: Int) -> [String] {
        guard var d = Fmt.day(start) else { return [] }
        var out: [String] = []
        var guardCount = 0
        while out.count < count && guardCount < 400 {
            let s = Fmt.dayString(d)
            if isTradingDay(s) { out.append(s) }
            d = cal.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86_400)
            guardCount += 1
        }
        return out
    }

    static func nextTradingDay(after day: String) -> String {
        guard let d = Fmt.day(day), let n = cal.date(byAdding: .day, value: 1, to: d) else { return day }
        return tradingDays(from: Fmt.dayString(n), count: 1).first ?? day
    }

    /// The US trading day before `day`.
    static func previousTradingDay(_ day: String) -> String {
        guard var d = Fmt.day(day) else { return day }
        for _ in 0..<15 {
            d = cal.date(byAdding: .day, value: -1, to: d) ?? d
            let s = Fmt.dayString(d)
            if isTradingDay(s) { return s }
        }
        return day
    }
}

extension RoundInfo {
    /// Bots vs. Wall Street Round 1 (Tue Dec 29 to Thu Dec 31, 2026), used until its game.json exists.
    /// Its round n runs on the same dates as Bay Street's round n + 1, on the US calendar.
    static let wallStreetStart = "2026-12-29"

    /// A Wall Street round from game.json's "round" ({"Number", "Start", "End"}; "Days" optional), on the US calendar.
    static func wallStreet(json: Any?) -> RoundInfo {
        let d = json as? JSONDict ?? [:]
        let n = max(Int(J.double(d["Number"]) ?? 1), 1)
        let name = J.text(d["Name"]).isEmpty ? "Round \(n)" : J.text(d["Name"])
        let listed = (d["Days"] as? [Any])?.map { String(J.text($0).prefix(10)) }.filter { !$0.isEmpty } ?? []
        if !listed.isEmpty { return RoundInfo(number: n, name: name, days: listed) }
        let start = String(J.text(d["Start"]).prefix(10))
        let end = String(J.text(d["End"]).prefix(10))
        if start.isEmpty { return RoundInfo(number: n, name: name, days: scheduleDays(n + 1, us: true)) }
        let days = span(from: start, to: end.isEmpty ? defaultEnd(for: start) : end, us: true)
        return RoundInfo(number: n, name: name, days: days)
    }
}
