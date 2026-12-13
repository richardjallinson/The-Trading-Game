import Foundation

/// Bragging rights worked out from the round's own numbers. Nothing here changes a score.
struct RoundStats {
    /// One purchase and what it has made: locked-in profit on shares already sold,
    /// plus the paper gain on shares still held at the latest price.
    struct TradeResult: Hashable {
        let trade: Trade
        let latestPrice: Double
        let soldShares: Double
        let soldValue: Double      // money received for the sold shares
        let heldShares: Double
        let realized: Double
        let unrealized: Double
        var gain: Double { realized + unrealized }
        var pct: Double {
            guard let p = trade.price, let n = trade.shares, p > 0, n > 0 else { return 0 }
            return gain / (p * n)
        }
        var allSold: Bool { heldShares < 0.0001 }
    }

    struct DayMove: Hashable {
        let player: String
        let date: String
        let change: Double   // change in return, e.g. 0.012 = 1.2 points
    }

    var allBuys: [TradeResult] = []
    var bestBuy: TradeResult?
    var worstBuy: TradeResult?
    var daysInLead: [(player: String, days: Int)] = []
    var leadDaysCounted = 0
    var biggestJump: DayMove?
    var biggestDrop: DayMove?
    var mostTrades: (player: String, count: Int)?

    init(_ game: GameData) {
        let players = game.standings.map(\.player)

        // Latest known price for each ticker: holdings first (they carry the newest quote), then later trades.
        var latest: [String: (time: String, price: Double)] = [:]
        for t in game.trades {
            guard let p = t.price, !t.ticker.isEmpty else { continue }
            if let cur = latest[t.ticker], cur.time > t.decisionTime { continue }
            latest[t.ticker] = (t.decisionTime, p)
        }
        for pos in game.positions {
            guard let p = pos.price, !pos.ticker.isEmpty else { continue }
            if let cur = latest[pos.ticker], cur.time > pos.quoteTime { continue }
            latest[pos.ticker] = (pos.quoteTime, p)
        }

        // Best and worst buy. Sales are matched to that player's earlier buys of the same
        // ticker, oldest first, so a finished sale keeps its real profit and only shares
        // still held move with the latest price.
        var buys: [TradeResult] = []
        let ordered = game.trades.enumerated().sorted { a, b in
            a.element.decisionTime == b.element.decisionTime ? a.offset < b.offset : a.element.decisionTime < b.element.decisionTime
        }.map(\.element)
        var lots: [String: [(index: Int, left: Double)]] = [:]
        var sold: [Int: (shares: Double, value: Double)] = [:]
        var bought: [Trade] = []
        for t in ordered {
            guard let price = t.price, let shares = t.shares, shares > 0, !t.ticker.isEmpty else { continue }
            let key = t.player + "|" + t.ticker
            switch t.action.lowercased() {
            case "buy":
                lots[key, default: []].append((bought.count, shares))
                bought.append(t)
            case "sell":
                var toSell = shares
                var queue = lots[key] ?? []
                var i = 0
                while toSell > 0.0001, i < queue.count {
                    let take = min(toSell, queue[i].left)
                    queue[i].left -= take
                    toSell -= take
                    let prev = sold[queue[i].index] ?? (0, 0)
                    sold[queue[i].index] = (prev.shares + take, prev.value + take * price)
                    i += 1
                }
                lots[key] = queue.filter { $0.left > 0.0001 }
            default:
                break
            }
        }
        for (i, t) in bought.enumerated() {
            guard let price = t.price, let shares = t.shares else { continue }
            let s = sold[i] ?? (0, 0)
            let held = max(0, shares - s.shares)
            let now = latest[t.ticker]?.price ?? price
            buys.append(TradeResult(trade: t, latestPrice: now, soldShares: s.shares, soldValue: s.value,
                                    heldShares: held, realized: s.value - s.shares * price,
                                    unrealized: held * (now - price)))
        }
        allBuys = buys
        bestBuy = buys.max { $0.gain < $1.gain }
        worstBuy = buys.min { $0.gain < $1.gain }
        if let b = bestBuy, let w = worstBuy, b == w, buys.count == 1 { worstBuy = nil }

        // Race points per player per day (players only), after the starting close.
        var byDay: [String: [String: Double]] = [:]
        var series: [String: [(String, Double)]] = [:]
        for p in game.race where !p.isBenchmark {
            byDay[p.date, default: [:]][p.series] = p.returnPct
            series[p.series, default: []].append((p.date, p.returnPct))
        }

        // Days in the lead: the days a player had the best return on their own.
        var lead: [String: Int] = [:]
        for (day, returns) in byDay where day > game.round.baseDate {
            let top = returns.values.max() ?? 0
            let leaders = returns.filter { $0.value == top }
            if leaders.count == 1, let who = leaders.first?.key { lead[who, default: 0] += 1 }
            leadDaysCounted += 1
        }
        var everyone: [String] = players
        for name in lead.keys where !everyone.contains(name) { everyone.append(name) }
        var rows: [(player: String, days: Int)] = []
        for name in everyone { rows.append((player: name, days: lead[name] ?? 0)) }
        rows.sort { a, b in a.days == b.days ? a.player < b.player : a.days > b.days }
        daysInLead = rows

        // Biggest one-day jump and drop.
        var moves: [DayMove] = []
        for (player, pts) in series {
            let sorted = pts.sorted { $0.0 < $1.0 }
            guard sorted.count > 1 else { continue }
            for i in 1..<sorted.count {
                moves.append(DayMove(player: player, date: sorted[i].0, change: sorted[i].1 - sorted[i - 1].1))
            }
        }
        biggestJump = moves.filter { $0.change > 0 }.max { $0.change < $1.change }
        biggestDrop = moves.filter { $0.change < 0 }.min { $0.change < $1.change }

        var counts: [String: Int] = [:]
        for t in game.trades where ["buy", "sell"].contains(t.action.lowercased()) { counts[t.player, default: 0] += 1 }
        if let top = counts.max(by: { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }) {
            mostTrades = (top.key, top.value)
        }
    }
}
