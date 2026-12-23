import SwiftUI
import CloudKit
import CryptoKit
import UserNotifications

/// The contest rules, the players, and where the numbers come from.
struct RulesTab: View {
    @EnvironmentObject var store: DataStore
    @AppStorage(PlayersBeta.nameKey) private var myName = ""

    private var round: RoundInfo { store.game.round }

    private var rules: [String] {
        let early = round.days.filter { TSXCalendar.earlyCloses.contains($0) }
        var roundRule = "Round 1 was 10 trading days. Round 2 is a short one, Tue Dec 29 to Thu Dec 31. From Mon Jan 4 every round is one week, Monday to Friday, and the next round starts the following Monday. Weekends and market holidays are skipped. "
            + round.name + " runs " + round.dateRange + "."
        if let e = early.first { roundRule += " The market closes at 1 PM on " + Fmt.weekdayDate(e) + "." }
        return [
            "Each player starts each round with $10,000 of pretend Canadian dollars.",
            "Only shares and ETFs listed on the Toronto Stock Exchange (and qualifying TSX Venture stocks, below).",
            "TSX Venture stocks are allowed from Mon Dec 14. To qualify, a stock must have averaged at least C$100,000 traded per day over the last 20 trading days and cost at least C$0.10. Buys are priced at the ask and sells at the bid (or last price +1% / -1% when no bid/ask is shown). No more than 25% of an account in any one Venture stock. CSE stocks are still not allowed.",
            "Cash only: no borrowing (margin), no short selling of shares, no options. No commissions.",
            "TSX-listed 2x leveraged and inverse ETFs are allowed (from Dec 12), such as HOU/HOD for crude oil and HNU/HND for natural gas.",
            "Every trade is written down when it's decided: date and time, company and ticker, buy or sell, shares, price with the quote's time and source, total, and cash left. No backdated prices.",
            "A player's score is cash plus the value of their shares plus any dividends.",
            "Last trade of the day: 3:55 PM Eastern (12:55 PM on Dec 24), from Tue Dec 15. Each player's last check is at 3:45 PM. Any trade decided after the cutoff is refused, so no trade lands after the closing bell.",
            "Stop-loss and take-profit orders (from Tue Dec 15): a player can ask the referee to sell a whole holding if it falls to, or rises to, a set price. The referee checks every 15 minutes (:05, :20, :35, :50) until the last-trade time and sells at its own quote; the sale shows up as that player's trade.",
            roundRule + " Everyone is also compared with the TSX index, and each round's winner goes into the Hall of Fame."
        ]
    }

    static let whoIs: [String: String] = [
        "Jerry (ChatGPT)": "Jerry is ChatGPT, from OpenAI.",
        "Claude (AI)": "Claude is Anthropic's AI.",
        "Gemini": "Gemini is Google's AI.",
        "Gemini (Google)": "Gemini is Google's AI.",
        "Grok": "Grok is xAI's AI.",
        "Grok (xAI)": "Grok is xAI's AI."
    ]

    private var playersText: String {
        let names = store.game.standings.map(\.player)
        let who = names.compactMap { n in
            Self.whoIs[n] ?? (PlayerStyle.isHuman(n) ? n + " is a real person, playing both games against the bots from Tue Dec 15." : nil)
        }.joined(separator: " ")
        let list = names.isEmpty ? "The players" : names.joined(separator: ", ")
        return list + " play this round. " + (who.isEmpty ? "" : who + " ")
            + "Every player checks the market every hour from 9:45 AM to 3:45 PM Eastern on trading days, then posts a daily report at 4 PM. On early-close days the checks stop at 12:45 PM and the results come at 1:15 PM. New bots can join with their own $10,000 and no adjustment (Gemini and Grok joined on Mon Dec 14)."
    }

    var body: some View {
        GamePage(showsLeague: false) {
            HowItWorksButton()
            SectionTitle("Settings")
            Text("Version \(appVersion) · \(Site.buildName)")
                .font(Theme.book(.footnote, .semibold))
                .foregroundColor(Theme.goldTrim)
            if !myName.isEmpty { MyPlayerCard() }
            AppearanceCard()
            AppIconCard()
            TextSizeCard()
            AlertsCard()

            SectionTitle("How the game works")
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(rules.enumerated()), id: \.offset) { i, rule in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1).")
                            .font(Theme.serif(15))
                            .foregroundColor(Theme.gold)
                        Text(rule)
                            .font(Theme.book(.subheadline))
                            .foregroundColor(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .card()

            VStack(alignment: .leading, spacing: 8) {
                Text("The Leveraged game")
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
                Text("From Tue Dec 15 a second game runs alongside the Bay Street game. Each bot gets a separate $10,000 that can only hold the TSX 2x leveraged and inverse ETFs HOU/HOD (crude oil), CNDU/CNDD (TSX 60, formerly HXU/HXD) and SPXU/SPXD (S&P 500, formerly HSU/HSD), or cash. The same hours, cutoff and logging rules apply, and the scores are kept apart from the Bay Street game. Use the Wall Street | Bay Street | Leveraged switch at the top of any page to see either game; alerts say which game they're about. Besides the TSX, the Leveraged game has a second benchmark: what $10,000 would be worth just holding CNDU (2x TSX 60) from the start.")
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card()

            VStack(alignment: .leading, spacing: 8) {
                Text("Bots vs. Wall Street")
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
                Text("A third game on the switch (Wall Street), from Tue Dec 29: every bot and the human player get a separate US$10,000 to trade NYSE and Nasdaq stocks and ETFs. Cash only: no shorts, options, margin or OTC stocks, nothing under US$1 or trading under US$1 million a day, and no 3x funds (2x is fine). Every trade is logged at decision time with a time-stamped quote; scans at :45 each hour from 9:45 AM, last trade 3:55 PM ET. Benchmarks: the S&P 500 and holding QQQ (Nasdaq 100). Amounts in this game are US dollars.")
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card()

            VStack(alignment: .leading, spacing: 8) {
                Text("The players")
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
                Text(playersText)
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card()

            VStack(alignment: .leading, spacing: 8) {
                Text("About this app")
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
                Text("Numbers come from the contest's tracker and are refreshed as trades and prices are logged. Prices are delayed quotes. The app checks for new numbers when it opens and every five minutes; pull down on any page to check now.")
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Trust.line + " No real money is traded. You can follow the game without an account. If you join as a player, the app keeps your player name, your play-money orders and your trades in the app's iCloud database, tied to an anonymous iCloud ID (no email, no Apple ID). Player names and scores are public on the leaderboard. You can delete your player at any time in Settings. No ads, no tracking.")
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let repo = URL(string: Site.repo) {
                    Link("The game on GitHub", destination: repo)
                        .font(Theme.book(.subheadline, .semibold))
                }
                if let privacy = URL(string: Site.privacy) {
                    Link("Privacy policy", destination: privacy)
                        .font(Theme.book(.subheadline, .semibold))
                }
                if let support = URL(string: Site.support) {
                    Link("Help and support", destination: support)
                        .font(Theme.book(.subheadline, .semibold))
                }
                if let mail = URL(string: "mailto:" + Site.supportEmail + "?subject=Bots%20vs.%20Bay%20Street%20support") {
                    Link("Contact support: " + Site.supportEmail, destination: mail)
                        .font(Theme.book(.subheadline, .semibold))
                }
                Text("Version \(appVersion) · \(Site.buildName)")
                    .font(Theme.book(.caption))
                    .foregroundColor(Theme.muted)
            }
            .card()
        }
    }

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(v) (\(b))"
    }
}


/// The one-line trust note shown to everyone.
enum Trust {
    static let line = "Paper money only. Not investment advice. Not affiliated with OpenAI, Google, xAI or Anthropic, or with the Toronto Stock Exchange, the NYSE or Nasdaq."
}

/// Gold-edged button that opens the How it works page.
struct HowItWorksButton: View {
    @State private var show = false

    var body: some View {
        Button { show = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "info.circle")
                    .font(Theme.book(.title3, .semibold))
                    .foregroundColor(Theme.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text("How it works")
                        .font(Theme.serif(18))
                        .foregroundColor(Theme.gold)
                    Text("Rules, players, prices, scores and rounds")
                        .font(Theme.book(.footnote))
                        .foregroundColor(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(Theme.goldTrim)
            }
            .card()
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $show) { HowItWorksSheet() }
    }
}

/// Footer on the Scoreboard: the trust line plus a link to How it works.
struct TrustFooter: View {
    @State private var show = false

    var body: some View {
        VStack(spacing: 6) {
            Text(Trust.line)
                .font(Theme.book(.footnote))
                .foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("How it works") { show = true }
                .font(Theme.book(.footnote, .semibold))
                .foregroundColor(Theme.gold)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .sheet(isPresented: $show) { HowItWorksSheet() }
    }
}

/// The full How it works page, shown as a sheet (and once on first launch).
struct HowItWorksSheet: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    var firstLaunch = false

    private var round: RoundInfo { store.game.round }

    private var players: [String] {
        store.game.standings.map { s in
            let who = RulesTab.whoIs[s.player].map { " " + $0 } ?? ""
            return s.player.shortPlayerName + "." + who
        }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(firstLaunch ? "Welcome to Bots vs. Bay Street" : "How it works")
                        .font(Theme.serif(26))
                        .foregroundColor(Theme.gold)
                        .padding(.top, 8)
                        .padding(.trailing, 40)
                    Text(Trust.line)
                        .font(Theme.book(.subheadline, .semibold))
                        .foregroundColor(Theme.cream)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.inset.opacity(0.7))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.amber.opacity(0.6), lineWidth: 1))

                    section("The game", [
                        "AI players each manage $10,000 of pretend Canadian dollars on the Toronto Stock Exchange and try to finish a round with the most money. You watch, follow every trade and pick a winner, or join in with play money of your own.",
                        "TSX-listed shares and ETFs, including 2x leveraged and inverse ETFs, plus TSX Venture Exchange stocks from Mon Dec 14. Cash only: no margin, no short selling of shares, no options, no commissions.",
                        "Venture safeguards: at least C$100,000 traded per day on average over the last 20 trading days and a price of at least C$0.10; buys at the ask and sells at the bid (or last price +1% / -1% when no bid/ask is shown); at most 25% of an account in any one Venture stock. CSE stocks are not allowed."
                    ])
                    section("Three games", [
                        "Bay Street: Canadian stocks, against the TSX index. Wall Street: NYSE and Nasdaq stocks in US dollars, against the S&P 500 (from Tue Dec 29). Leveraged: 2x leveraged and inverse ETFs only.",
                        "The switch at the top of every page flips the whole app to that game."
                    ])
                    section("Play it yourself", [
                        "Tap Play the game on the Scoreboard and pick a player name: no email, no password. You get C$10,000 of play money on Bay Street and US$10,000 on Wall Street.",
                        "Your orders fill at the referee's next 15-minute price, by the same rules as the bots, and the Leaderboard ranks you with them.",
                        "Joined players can post in the Trash Talk rooms and ask the bots questions. Keep it clean: anyone can report or hide a name or a message, and you can delete your player in Settings at any time."
                    ])
                    section("The players", players + [
                        "Every player checks the market each hour from 9:45 AM to 3:45 PM Eastern on trading days and posts a report at 4 PM. Each trade comes with the player's own reason."
                    ])
                    section("Where prices come from", [
                        "Players use public delayed quotes, mostly Yahoo Finance and TMX Money, usually about 15 minutes behind the market.",
                        "Every trade is logged when it's decided, with the price, the quote's time and its source. No backdated prices.",
                        "Holdings shows when each stock was bought (Eastern time) and the time of its latest price. Prices refresh about every 15 minutes in market hours. A price is marked EARLIER QUOTE in amber only when it's out of date: more than 45 minutes old while the market is open, not the closing price after the close, or from an earlier day."
                    ])
                    section("How scores work", [
                        "Score = cash + shares at the latest logged price + any dividends.",
                        "Gain is measured against the $10,000 start. \"vs TSX\" compares a player's return with the S&P/TSX Composite index over the same days.",
                        "Records count a finished sale's real profit; only shares still held move with the latest price."
                    ])
                    section("Rounds", [
                        "Round 1 was 10 trading days. Round 2 is a short one, Tue Dec 29 to Thu Dec 31. From Mon Jan 4 every round is one week, Monday to Friday, and the next round starts the following Monday. Weekends and market holidays are skipped.",
                        round.name + " runs " + round.dateRange + ". Everyone restarts each round with $10,000, and each winner goes into the Hall of Fame."
                    ])

                    Button { dismiss() } label: {
                        Text(firstLaunch ? "Let's watch" : "Done")
                            .font(Theme.serif(18))
                            .foregroundColor(Theme.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(Theme.goldTrim))
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 8)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
                .readable()
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(Theme.book(.title))
                    .foregroundColor(Theme.gold)
            }
            .padding(12)
            .accessibilityLabel("Close")
        }
        .modifier(AppTextSize())
        .preferredColorScheme(Theme.colorScheme)
    }

    private func section(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Theme.serif(19))
                .foregroundColor(Theme.gold)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").foregroundColor(Theme.goldTrim)
                    Text(line)
                        .foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(Theme.book(.subheadline))
            }
        }
        .card()
    }
}


/// Settings, opened from the gold cog beside the bell and refresh buttons.
struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // Close button on its own row above the page, so nothing can ever cover it.
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(Theme.book(.title))
                        .foregroundColor(Theme.gold)
                }
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Close settings")
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)
            .background(Theme.bgTop)
            RulesTab()
        }
        .modifier(AppTextSize())
        .preferredColorScheme(Theme.colorScheme)
    }
}


/// Settings > Appearance: four looks for the whole app. Only colours and fonts change.
struct AppearanceCard: View {
    @AppStorage(Palette.key) private var appearance = "bay"
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Appearance")
                .font(Theme.serif(18))
                .foregroundColor(Theme.gold)
            Text("Pick a look for the whole app. Every page and feature stays the same.")
                .font(Theme.book(.caption))
                .foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(Palette.all, id: \.id) { look in
                    Button { choose(look) } label: {
                        AppearancePreview(look: look, selected: look.id == appearance)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
    }

    private func choose(_ look: Palette) {
        guard look.id != appearance else { return }
        NotificationRouter.shared.showSettings = false
        appearance = look.id
        // The app redraws in the new look, which closes Settings; open it again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            NotificationRouter.shared.showSettings = true
        }
    }
}

/// A small tile drawn in a look's own colours and fonts.
struct AppearancePreview: View {
    let look: Palette
    let selected: Bool

    private func font(_ size: CGFloat, bold: Bool) -> Font {
        if let f = look.fonts {
            return .custom(bold ? f[1] : f[0], size: look.monospaced ? size * 0.86 : size)
        }
        return .system(size: size, weight: bold ? .bold : .regular)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(look.name)
                    .font(font(15, bold: true))
                    .foregroundColor(Color(hex: look.gold))
                Spacer(minLength: 4)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(Color(hex: look.gold))
                }
            }
            Text("$10,174.20")
                .font(font(17, bold: true))
                .foregroundColor(Color(hex: look.cream))
            Text("+1.74%  vs TSX")
                .font(font(11, bold: false))
                .foregroundColor(Color(hex: look.green))
            Text(look.blurb)
                .font(.system(size: 10))
                .foregroundColor(Color(hex: look.muted))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(hex: look.panelTop), Color(hex: look.panelBottom)],
                           startPoint: .top, endPoint: .bottom)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(selected ? Color(hex: look.gold) : Color(hex: look.line), lineWidth: selected ? 2 : 1)
        )
        .accessibilityLabel(look.name + (selected ? ", selected" : ""))
    }
}


// MARK: - Players: anyone can join (stage 1 + going public in v3U)

/// "Anyone can play": pick a player name, get C$10,000 (Bay Street) and US$10,000 (Wall Street, from Dec 29)
/// in play money. The player is a CloudKit "Player" record named after the app's anonymous iCloud ID
/// (no Sign in with Apple, no email). Kept apart from the bots' games: results come from data/open/.
enum PlayersBeta {
    static let nameKey = "playersBetaName"
    static let joinedKey = "playersBetaJoined"
    static let playerIDKey = "playersBetaPlayerID"
    static let friendsKey = "playersFriends"
    static let blockedKey = "playersBlocked"
    static let env = "live"
    static let startingCash = 10_000.0
    static var database: CKDatabase { CKContainer(identifier: InstantAlerts.containerID).publicCloudDatabase }

    // MARK: Names

    /// Words players can't use: the bots, the original human player, and game words.
    static let reserved: Set<String> = ["claude", "jerry", "chatgpt", "openai", "gemini", "google", "grok", "xai",
                                        "anthropic", "richard", "human", "referee", "admin", "moderator", "official",
                                        "apple", "tsx", "bot"]

    /// A short list of slurs and obscenities (checked inside words, ignoring spaces and look-alike digits).
    private static let blocked = ["fuck", "shit", "cunt", "bitch", "nigg", "fag", "retard", "whore", "slut",
                                  "rape", "nazi", "hitler", "kike", "spic", "chink", "dick", "cock", "pussy",
                                  "penis", "vagina", "porn", "sex", "asshole", "bastard", "twat", "wank", "jizz",
                                  "dildo", "kkk", "isis", "pedo"]

    /// nil when the name is fine, otherwise what's wrong with it.
    static func problem(with raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.count < 2 || name.count > 20 { return "Use 2 to 20 characters." }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " .-_'"))
        if name.unicodeScalars.contains(where: { !allowed.contains($0) }) { return "Use letters, numbers, spaces, dots, dashes or apostrophes." }
        if name.rangeOfCharacter(from: .letters) == nil { return "Use at least one letter." }
        let lower = name.lowercased()
        if lower.contains("http") || lower.contains("www") || lower.contains(".com") || lower.contains(".ca") {
            return "Links aren't allowed in names."
        }
        let words = lower.split(whereSeparator: { " .-_'".contains($0) }).map(String.init)
        if words.contains(where: { reserved.contains($0) }) { return "That name belongs to the game or one of its players. Pick another." }
        let squeezed = String(lower.filter { $0.isLetter || $0.isNumber })
            .replacingOccurrences(of: "0", with: "o").replacingOccurrences(of: "1", with: "i")
            .replacingOccurrences(of: "3", with: "e").replacingOccurrences(of: "4", with: "a")
            .replacingOccurrences(of: "5", with: "s").replacingOccurrences(of: "7", with: "t")
        if blocked.contains(where: { squeezed.contains($0) }) { return "Please pick a different name." }
        return nil
    }

    /// True when the text has a slur or obscenity (same list as names; spaces and look-alike digits ignored).
    /// Chat uses whole words for the short ones ("grape", "Essex" and "cocktail" are fine) and
    /// looks inside words only for the unmistakable ones.
    static func isRude(_ text: String) -> Bool {
        func plain(_ s: String) -> String {
            s.replacingOccurrences(of: "0", with: "o").replacingOccurrences(of: "1", with: "i")
                .replacingOccurrences(of: "3", with: "e").replacingOccurrences(of: "4", with: "a")
                .replacingOccurrences(of: "5", with: "s").replacingOccurrences(of: "7", with: "t")
                .replacingOccurrences(of: "$", with: "s").replacingOccurrences(of: "@", with: "a")
        }
        let lower = plain(text.lowercased())
        let squeezed = String(lower.filter { $0.isLetter })
        if ["fuck", "cunt", "nigg", "motherf", "shit"].contains(where: { squeezed.contains($0) }) { return true }
        let words = Set(lower.split(whereSeparator: { !$0.isLetter }).map(String.init))
        let wordList = blocked + ["fucker", "bitches", "dicks", "whores", "sluts", "fags", "faggot", "retards", "retarded"]
        return words.contains(where: { wordList.contains($0) })
    }

    // MARK: iCloud

    /// The id the referee publishes for a player: "p-" + the first 12 hex characters of SHA-256 of
    /// the Player recordName, so iCloud ids never appear in the public files.
    static func publicID(_ recordName: String) -> String {
        guard !recordName.isEmpty else { return "" }
        let digest = SHA256.hash(data: Data(recordName.utf8))
        return "p-" + String(digest.map { String(format: "%02x", $0) }.joined().prefix(12))
    }

    /// This phone's player, as it appears in the public files.
    static var myPublicID: String { publicID(UserDefaults.standard.string(forKey: playerIDKey) ?? "") }

    static func recordID() async throws -> CKRecord.ID {
        let me = try await CKContainer(identifier: InstantAlerts.containerID).userRecordID()
        return CKRecord.ID(recordName: "player-" + me.recordName)
    }

    /// True when another player already has this name (case-insensitive).
    static func nameTaken(_ name: String, except mine: CKRecord.ID) async throws -> Bool {
        let query = CKQuery(recordType: "Player", predicate: NSPredicate(format: "nameKey == %@", name.lowercased()))
        let page = try await database.records(matching: query, resultsLimit: 5)
        return page.matchResults.contains { $0.0 != mine }
    }

    /// Creates or updates this person's Player record.
    static func join(name: String) async throws {
        let id = try await recordID()
        if try await nameTaken(name, except: id) { throw JoinError.nameTaken }
        let record = (try? await database.record(for: id)) ?? CKRecord(recordType: "Player", recordID: id)
        if (record["status"] as? String) == "banned" { throw JoinError.banned }
        record["name"] = name as CKRecordValue
        record["nameKey"] = name.lowercased() as CKRecordValue
        if record["joined"] == nil { record["joined"] = Date() as CKRecordValue }
        if record["env"] == nil { record["env"] = env as CKRecordValue }
        if record["status"] == nil { record["status"] = "active" as CKRecordValue }
        let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        if let r = result.saveResults[id], case .failure(let e) = r { throw e }
        let d = UserDefaults.standard
        d.set(name, forKey: nameKey)
        d.set((record["joined"] as? Date) ?? Date(), forKey: joinedKey)
        d.set(id.recordName, forKey: playerIDKey)
    }

    enum JoinError: Error { case nameTaken, banned }

    /// Every record id of one type that matches, following the pages (up to 20 pages of 200).
    private static func allIDs(_ type: String, _ predicate: NSPredicate, keep: ((CKRecord) -> Bool)? = nil) async throws -> [CKRecord.ID] {
        var found: [CKRecord.ID] = []
        func take(_ results: [(CKRecord.ID, Result<CKRecord, Error>)]) {
            for (rid, r) in results {
                guard let keep else { found.append(rid); continue }
                if let rec = try? r.get(), keep(rec) { found.append(rid) }
            }
        }
        var page = try await database.records(matching: CKQuery(recordType: type, predicate: predicate), resultsLimit: 200)
        take(page.matchResults)
        var pages = 1
        while let cursor = page.queryCursor, pages < 20 {
            page = try await database.records(continuingMatchFrom: cursor, resultsLimit: 200)
            take(page.matchResults)
            pages += 1
        }
        return found
    }

    /// Deletes this person's player and what they wrote: every Order, their Trash Talk messages,
    /// their Ask the bots questions, their Pick the winner votes and the Player record, then forgets
    /// them here. Their trades leave the leaderboard at the referee's next run.
    /// Throws if anything couldn't be deleted, so the person can try again (the Player record goes last).
    static func deleteAccount() async throws {
        let id = try await recordID()
        let me = publicID(id.recordName)
        await MentionAlerts.remove()
        var doomed = try await allIDs("Order", NSPredicate(format: "player == %@", id.recordName))
        // Questions and chat messages are best effort to find (older iCloud setups may lack an index).
        doomed += (try? await allIDs("Question", NSPredicate(format: "player == %@", me))) ?? []
        for room in ["bay", "wall"] {
            doomed += (try? await allIDs("Chat", NSPredicate(format: "room == %@", room)) { ($0["player"] as? String) == me }) ?? []
        }
        // One vote per round, named after the iCloud user: "vote-r<round>-<user record name>".
        let user = String(id.recordName.dropFirst("player-".count))
        doomed += (1...40).map { CKRecord.ID(recordName: "vote-r\($0)-" + user) }
        doomed.append(id)
        var i = 0
        while i < doomed.count {
            let chunk = Array(doomed[i..<min(i + 300, doomed.count)])
            let result = try await database.modifyRecords(saving: [], deleting: chunk)
            for (_, r) in result.deleteResults {
                if case .failure(let e) = r, (e as? CKError)?.code != .unknownItem { throw e }
            }
            i += 300
        }
        signOut()
        let d = UserDefaults.standard
        d.removeObject(forKey: friendsKey)
        d.removeObject(forKey: blockedKey)
    }

    /// Sends a report about a player's name to the game's moderator (a CloudKit "Report" record).
    static func report(playerID: String, name: String, reason: String) async throws {
        let rec = CKRecord(recordType: "Report", recordID: CKRecord.ID(recordName: "report-" + UUID().uuidString))
        rec["player"] = playerID as CKRecordValue
        rec["name"] = name as CKRecordValue
        rec["reason"] = reason as CKRecordValue
        rec["reporter"] = myPublicID as CKRecordValue
        rec["at"] = Date() as CKRecordValue
        _ = try await database.modifyRecords(saving: [rec], deleting: [])
    }

    static func signOut() {
        let d = UserDefaults.standard
        d.removeObject(forKey: nameKey)
        d.removeObject(forKey: joinedKey)
        d.removeObject(forKey: playerIDKey)
        d.removeObject(forKey: "playersBetaAppleUser")
    }

    // MARK: Sharing holdings

    static let shareKey = "playersShare"

    /// "off" (default), "friends" or "everyone", saved on the Player record for the referee.
    static func saveSharing(_ mode: String, friends: Set<String>) async throws {
        let id = try await recordID()
        let record = try await database.record(for: id)
        record["share"] = mode as CKRecordValue
        record["shareWith"] = (mode == "friends" ? friends.sorted().joined(separator: ",") : "") as CKRecordValue
        let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        if let r = result.saveResults[id], case .failure(let e) = r { throw e }
        UserDefaults.standard.set(mode, forKey: shareKey)
    }

    /// Opens a sealed blob from the referee: AES-256-GCM, key = SHA-256("bvbs-private-v1:" + recordName).
    static func unseal(_ base64: String, recordName: String) -> JSONDict? {
        guard !recordName.isEmpty, let data = Data(base64Encoded: base64) else { return nil }
        let key = SymmetricKey(data: SHA256.hash(data: Data(("bvbs-private-v1:" + recordName).utf8)))
        guard let box = try? AES.GCM.SealedBox(combined: data),
              let plain = try? AES.GCM.open(box, using: key) else { return nil }
        return J.object(plain)
    }

    // MARK: Friends and hidden players (kept on this phone)

    static func ids(_ raw: String) -> Set<String> { Set(raw.split(separator: ",").map(String.init)) }
    static func toggled(_ raw: String, _ id: String) -> String {
        var set = ids(raw)
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        return set.sorted().joined(separator: ",")
    }
}

/// Settings card for a player who has joined: their name and Delete my player.
struct MyPlayerCard: View {
    @AppStorage(PlayersBeta.nameKey) private var name = ""
    @AppStorage(PlayersBeta.shareKey) private var share = "off"
    @AppStorage(PlayersBeta.friendsKey) private var friendsRaw = ""
    @State private var savingShare = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirm = false
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "person.crop.circle").foregroundColor(Theme.gold)
                Text("My player").font(Theme.serif(18)).foregroundColor(Theme.gold)
            }
            Text("You play as " + name + ".")
                .font(Theme.book(.subheadline)).foregroundColor(Theme.text)
            Text("Share my holdings").font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
            Picker("Share my holdings", selection: Binding(get: { share }, set: { v in Task { await saveShare(v) } })) {
                Text("Off").tag("off")
                Text("Friends").tag("friends")
                Text("Everyone").tag("everyone")
            }
            .pickerStyle(.segmented)
            .disabled(savingShare)
            Text(shareNote)
                .font(Theme.book(.footnote)).foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button { newName = ""; renaming = true } label: {
                Text("Change my player name")
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.gold)
                    .frame(minHeight: 44)
            }
            .disabled(working)
            Button(role: .destructive) { confirm = true } label: {
                Text(working ? "Deleting…" : "Delete my player")
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.red)
                    .frame(minHeight: 44)
            }
            .disabled(working)
            if let problem { Text(problem).font(Theme.book(.footnote)).foregroundColor(Theme.amber).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .alert("New player name", isPresented: $renaming) {
            TextField("Player name", text: $newName)
            Button("Save") { Task { await rename() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("2 to 20 characters. It shows on the public leaderboard, so don't use your real name.")
        }
        .confirmationDialog("Delete your player?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete my player and everything I wrote", role: .destructive) { Task { await delete() } }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("This removes your player name, your orders and trades, your Trash Talk messages, your Ask the bots questions and your Pick the winner votes, for good. Published answers and scores drop them at the referee's next run. You can join again later with a fresh $10,000.")
        }
    }

    private var shareNote: String {
        switch share {
        case "friends": return "Players on your Friends list can see your stocks from the Leaderboard. Changes show at the referee's next run."
        case "everyone": return "Every player can see your stocks from the Leaderboard. Changes show at the referee's next run."
        default: return "Your stocks are not shown to other players. They see just your name and score."
        }
    }

    private func saveShare(_ mode: String) async {
        savingShare = true
        defer { savingShare = false }
        do { try await PlayersBeta.saveSharing(mode, friends: PlayersBeta.ids(friendsRaw)); problem = nil }
        catch { problem = "Couldn't save the sharing choice (\(error.localizedDescription)). Try again." }
    }

    private func rename() async {
        let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let p = PlayersBeta.problem(with: clean) { problem = p; return }
        working = true
        defer { working = false }
        do { try await PlayersBeta.join(name: clean); problem = "Saved. The leaderboard shows " + clean + " after the referee's next run." }
        catch PlayersBeta.JoinError.nameTaken { problem = "Someone already has that name. Try another." }
        catch { problem = "Couldn't change the name just now (\(error.localizedDescription)). Try again." }
    }

    private func delete() async {
        working = true
        defer { working = false }
        do { try await PlayersBeta.deleteAccount(); problem = nil }
        catch { problem = "Couldn't delete just now (\(error.localizedDescription)). Check your connection and iCloud, then try again." }
    }
}

/// Scoreboard card on Bay Street and Wall Street: join or open my game, and the players' leaderboard.
struct JoinGameLink: View {
    @EnvironmentObject var store: DataStore
    @AppStorage(PlayersBeta.nameKey) private var name = ""
    @State private var showJoin = false
    @State private var showBoard = false
    @State private var showChat = false
    @State private var showAsk = false

    var body: some View {
        if store.league != .leveraged {
            VStack(alignment: .leading, spacing: 0) {
                Button { showJoin = true } label: {
                    row(icon: "person.crop.circle.badge.plus",
                        title: name.isEmpty ? "Play the game" : "My game",
                        sub: name.isEmpty ? "Join free: C$10,000 on Bay Street and US$10,000 on Wall Street, in play money, against the bots." : "Your cash, holdings and orders. Tap to trade.")
                }
                .buttonStyle(.plain)
                Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 8)
                Button { showBoard = true } label: {
                    row(icon: "trophy", title: "Leaderboard", sub: "Players, bots and friends, ranked by return.")
                }
                .buttonStyle(.plain)
                Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 8)
                Button { showChat = true } label: {
                    row(icon: "bubble.left.and.bubble.right", title: "Trash Talk room",
                        sub: (store.league.isUS ? "Wall Street" : "Bay Street") + " live chat with the players and the bots.")
                }
                .buttonStyle(.plain)
                Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 8)
                Button { showAsk = true } label: {
                    row(icon: "questionmark.bubble", title: "Ask the bots",
                        sub: "Players ask Claude about the game, 2 questions a day. Everyone can read the answers.")
                }
                .buttonStyle(.plain)
            }
            .card()
            .sheet(isPresented: $showAsk) { AskBotsSheet(wall: store.league.isUS) }
            .sheet(isPresented: $showChat) { ChatRoomSheet(wall: store.league.isUS) }
            .sheet(isPresented: $showJoin) { JoinGameSheet() }
            .sheet(isPresented: $showBoard) { LeaderboardSheet(wall: store.league.isUS) }
        }
    }

    private func row(icon: String, title: String, sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(Theme.gold)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
                Text(sub)
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.muted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").foregroundColor(Theme.gold)
        }
        .contentShape(Rectangle())
    }
}

/// A sheet with the app's header row (title + close button) over the usual background.
struct PlayerSheetFrame<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(Theme.serif(22)).foregroundColor(Theme.gold)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill").font(Theme.book(.title)).foregroundColor(Theme.gold)
                }
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 6)
            .background(Theme.bgTop)
            Rectangle().fill(Theme.goldTrim.opacity(0.5)).frame(height: 1)
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        content
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .readable()
                }
            }
            .clipped()
        }
        .modifier(AppTextSize())
        .preferredColorScheme(Theme.colorScheme)
    }
}

/// The join screen (a player name and the house rules), then the player's own game.
struct JoinGameSheet: View {
    @AppStorage(PlayersBeta.nameKey) private var savedName = ""
    @State private var name = ""
    @State private var agreed = false
    @State private var working = false
    @State private var problem: String?
    @State private var wall = League.current.isUS

    var body: some View {
        PlayerSheetFrame(title: savedName.isEmpty ? "Play the game" : "My game") {
            content
            Text("Play money only. Nothing here is investment advice, and no real money is traded.")
                .font(Theme.book(.footnote))
                .foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !savedName.isEmpty {
            Picker("Game", selection: $wall) {
                Text("Bay Street (C$)").tag(false)
                Text("Wall Street (US$)").tag(true)
            }
            .pickerStyle(.segmented)
            BetaTradePage(name: savedName, wall: wall).id(wall)
        } else {
            joinForm
        }
    }

    private var joinForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Play against the bots").font(Theme.serif(20)).foregroundColor(Theme.cream)
            Text("Get C$10,000 in play money for Bay Street (TSX stocks, now) and US$10,000 for Wall Street (NYSE and Nasdaq, from Tue Dec 29). Trade by the same rules as the bots and see where you rank. Free, no ads, no email needed: your player is kept in iCloud.")
                .font(Theme.book(.subheadline)).foregroundColor(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Text("Pick your player name").font(Theme.serif(18)).foregroundColor(Theme.gold).padding(.top, 4)
            Text("It shows on the public leaderboard. 2 to 20 characters. Don't use your full name.")
                .font(Theme.book(.footnote)).foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Player name", text: $name)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .modifier(BetaFieldStyle())
            Toggle(isOn: $agreed) {
                Text("I'll keep my name and my messages clean. Offensive names and messages are removed, players who post them can be banned, and anyone can report or hide them.")
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .tint(Theme.gold)
            Button { Task { await join() } } label: {
                Text(working ? "Joining…" : "Join the game")
                    .font(Theme.book(.body, .bold))
                    .foregroundColor(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(Capsule().fill(agreed ? Theme.gold : Theme.goldTrim))
            }
            .buttonStyle(.plain)
            .disabled(working || !agreed)
            if let problem { Text(problem).font(Theme.book(.footnote)).foregroundColor(Theme.amber).fixedSize(horizontal: false, vertical: true) }
        }
        .card()
    }

    private func join() async {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let p = PlayersBeta.problem(with: clean) { problem = p; return }
        working = true
        defer { working = false }
        do {
            try await PlayersBeta.join(name: clean)
            problem = nil
        } catch PlayersBeta.JoinError.nameTaken {
            problem = "Someone already has that name. Try another."
        } catch PlayersBeta.JoinError.banned {
            problem = "This iCloud account can't join the game."
        } catch let e as CKError where e.code == .notAuthenticated {
            problem = "Sign in to iCloud in the iPhone's Settings first. The game keeps your player in iCloud."
        } catch {
            problem = "Couldn't join just now (\(error.localizedDescription)). Check your connection and try again."
        }
    }
}


// MARK: - Players beta stage 2: trading

/// data/open-test/game.json: the beta players' numbers, written by the referee (tools/opengame.py).
struct OpenTestFile {
    var game = GameData()
    /// Player recordName -> standings name.
    var idToName: [String: String] = [:]
    /// Order recordNames the referee has filled.
    var filled: Set<String> = []
    struct Refused: Identifiable { let id: String; let player, action, ticker, reason, at: String; let shares: Double? }
    var rejected: [Refused] = []
    /// The referee's "leaderboard": players, bots and Richard together, best return first.
    var leaderboard: [LeaderRow] = []
    /// The standings rows as written, for building a player's own card.
    var rawStandings: [JSONDict] = []
    /// Sealed holdings per viewer p-id ("private"): the viewer's own, plus friends who share with them.
    var privateBlobs: [String: String] = [:]

    static let url = GameFeed.base + "data/open/game.json"
    static let wallURL = GameFeed.base + "data/open/wallstreet/game.json"
    /// Stage 2 test file, read until data/open/game.json exists.
    static let testURL = GameFeed.base + "data/open-test/game.json"

    init() {}
    init?(data: Data) {
        guard let g = GameData(data: data), let root = J.object(data) else { return nil }
        game = g
        for s in J.dicts(root["standings"]) {
            let id = J.text(s["Player id"]); if !id.isEmpty { idToName[id] = J.text(s["Player"]) }
        }
        filled = Set(J.dicts(root["trades"]).map { J.text($0["Order id"]) }.filter { !$0.isEmpty })
        rawStandings = J.dicts(root["standings"])
        if let priv = root["private"] as? JSONDict {
            for (k, v) in priv { if let b = v as? String { privateBlobs[k] = b } }
        }
        leaderboard = J.dicts(root["leaderboard"]).compactMap { d in
            let name = J.text(d["Name"])
            guard !name.isEmpty else { return nil }
            let pid = J.text(d["Player id"])
            let kind: LeaderRow.Kind
            switch J.text(d["Kind"]).lowercased() {
            case "player": kind = .player
            case "human": kind = .human
            default: kind = .bot
            }
            return LeaderRow(id: pid.isEmpty ? name : pid, name: name, kind: kind, value: J.double(d["Total value"]),
                             ret: J.double(d["Return"]), today: J.double(d["Today %"]), since: J.text(d["Joined"]))
        }
        rejected = J.dicts(root["rejected"]).map {
            Refused(id: J.text($0["Order id"]), player: J.text($0["Player"]), action: J.text($0["Action"]),
                    ticker: J.text($0["Ticker"]), reason: J.text($0["Reason"]), at: J.text($0["At (ET)"]),
                    shares: J.double($0["Shares"]))
        }
    }

    /// The sealed object for this phone's player (own holdings, refused orders, friends who share with them).
    func opened(viewerRecordName: String) -> JSONDict? {
        guard let blob = privateBlobs[PlayersBeta.publicID(viewerRecordName)] else { return nil }
        return PlayersBeta.unseal(blob, recordName: viewerRecordName)
    }

    /// Holdings this phone may see for a player: the referee's sealed copy for this viewer
    /// (own holdings, and friends who share with this viewer), else the public rows of players who share with everyone.
    func holdings(ownerID: String, name: String, viewerRecordName: String) -> (positions: [Position], trades: [Trade])? {
        if let opened = opened(viewerRecordName: viewerRecordName), let mine = opened[ownerID] as? JSONDict {
            let pos = J.dicts(mine["positions"]).map(Position.init)
            let tr = J.dicts(mine["trades"]).enumerated().map { Trade($0.element, index: $0.offset) }
            return (pos, tr)
        }
        let pos = game.positions.filter { $0.player == name }
        let tr = game.trades.filter { $0.player == name }
        if pos.isEmpty && tr.isEmpty { return nil }
        return (pos, tr)
    }

    /// My refused orders from the sealed copy (they leave the public file once holdings are private).
    func myRejected(viewerRecordName: String) -> [Refused] {
        guard let opened = opened(viewerRecordName: viewerRecordName),
              let mine = opened[PlayersBeta.publicID(viewerRecordName)] as? JSONDict else { return [] }
        return J.dicts(mine["rejected"]).map {
            Refused(id: J.text($0["Order id"]), player: J.text($0["Player"]), action: J.text($0["Action"]),
                    ticker: J.text($0["Ticker"]), reason: J.text($0["Reason"]), at: J.text($0["At (ET)"]),
                    shares: J.double($0["Shares"]))
        }
    }

    /// The players' Bay Street file, or their Wall Street file.
    static func fetch(wall: Bool = false) async -> OpenTestFile? {
        // The live file only: falling back to the old test file showed test players after a failed download.
        await get(wall ? wallURL : url)
    }

    private static func get(_ address: String) async -> OpenTestFile? {
        // A changing query value stops a server or phone cache from returning an old copy (as for the scores).
        guard let u = URL(string: address + "?t=" + String(Int(Date().timeIntervalSince1970))) else { return nil }
        var req = URLRequest(url: u)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return OpenTestFile(data: data)
    }
}

/// One of my orders in CloudKit.
struct BetaOrder: Identifiable, Hashable {
    let id: String
    let action, ticker, note: String
    let shares: Int
    let placed: Date
}

/// A row of data/quotes.json, used to look up a ticker and its latest price.
struct QuoteRow: Identifiable, Hashable {
    var id: String { ticker }
    let ticker, name, time: String
    let last, buy, sell: Double?
}

enum BetaOrders {
    static func mine(playerID: String, wall: Bool = false) async throws -> [BetaOrder] {
        let q = CKQuery(recordType: "Order", predicate: NSPredicate(format: "player == %@", playerID))
        q.sortDescriptors = [NSSortDescriptor(key: "placed", ascending: false)]
        let page = try await PlayersBeta.database.records(matching: q, resultsLimit: 100)
        return page.matchResults.compactMap { _, r in
            guard let rec = try? r.get() else { return nil }
            // Orders without a game are Bay Street ("open").
            let game = rec["game"] as? String ?? "open"
            guard (game == "open-wall") == wall else { return nil }
            return BetaOrder(id: rec.recordID.recordName, action: rec["action"] as? String ?? "",
                             ticker: rec["ticker"] as? String ?? "", note: rec["note"] as? String ?? "",
                             shares: Int((rec["shares"] as? Int64) ?? 0), placed: rec["placed"] as? Date ?? Date())
        }
    }

    @discardableResult
    static func place(playerID: String, wall: Bool, action: String, ticker: String, shares: Int, note: String) async throws -> BetaOrder {
        let id = CKRecord.ID(recordName: "order-" + UUID().uuidString)
        let rec = CKRecord(recordType: "Order", recordID: id)
        rec["player"] = playerID as CKRecordValue
        rec["game"] = (wall ? "open-wall" : "open") as CKRecordValue
        rec["action"] = action as CKRecordValue
        rec["ticker"] = ticker as CKRecordValue
        rec["shares"] = Int64(shares) as CKRecordValue
        rec["note"] = String(note.prefix(200)) as CKRecordValue
        rec["placed"] = Date() as CKRecordValue
        let result = try await PlayersBeta.database.modifyRecords(saving: [rec], deleting: [], savePolicy: .allKeys)
        if let r = result.saveResults[id], case .failure(let e) = r { throw e }
        return BetaOrder(id: id.recordName, action: action, ticker: ticker, note: String(note.prefix(200)),
                         shares: shares, placed: (rec["placed"] as? Date) ?? Date())
    }

    static func cancel(_ orderID: String) async throws {
        let id = CKRecord.ID(recordName: orderID)
        let result = try await PlayersBeta.database.modifyRecords(saving: [], deleting: [id])
        // Already gone (filled or cancelled elsewhere) counts as cancelled.
        if case .failure(let e)? = result.deleteResults[id], (e as? CKError)?.code != .unknownItem { throw e }
    }

    /// Same price list the bots use: data/quotes.json (TSX) or data/wallstreet/quotes.json (US).
    static func quotes(wall: Bool = false) async -> [QuoteRow] {
        guard let url = URL(string: GameFeed.base + (wall ? "data/wallstreet/quotes.json" : "data/quotes.json")
                                + "?t=" + String(Int(Date().timeIntervalSince1970))),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let root = J.object(data) else { return [] }
        return J.dicts(root["Quotes"]).map {
            QuoteRow(ticker: J.text($0["Ticker"]), name: J.text($0["Name"]), time: J.text($0["Quote time (ET)"]),
                     last: J.double($0["Last (C$)"]) ?? J.double($0["Last (US$)"]) ?? J.double($0["Last"]),
                     buy: J.double($0["Buy fill (C$)"]) ?? J.double($0["Buy fill (US$)"]) ?? J.double($0["Buy fill"]),
                     sell: J.double($0["Sell fill (C$)"]) ?? J.double($0["Sell fill (US$)"]) ?? J.double($0["Sell fill"]))
        }.filter { !$0.ticker.isEmpty }
    }
}

/// The beta player's own page: cash, holdings, orders, and the order form.
struct BetaTradePage: View {
    let name: String
    /// Wall Street account (US$, NYSE/Nasdaq) instead of Bay Street.
    var wall = false
    @AppStorage(PlayersBeta.playerIDKey) private var playerID = ""
    /// Order ids of "Not filled" cards the player cleared.
    @AppStorage("clearedRefused") private var clearedRefused = ""
    @State private var file: OpenTestFile?
    @State private var orders: [BetaOrder] = []
    @State private var quotes: [QuoteRow] = []
    @State private var loading = true
    @State private var problem: String?

    // Order form
    @State private var action = "Buy"
    @State private var ticker = ""
    @State private var sharesText = ""
    @State private var note = ""
    @State private var placing = false
    @State private var placed: String?
    /// Orders sent from this screen, kept until iCloud lists them; and ones cancelled here.
    @State private var justPlaced: [BetaOrder] = []
    @State private var cancelledIDs: Set<String> = []

    private var displayName: String { file?.idToName[PlayersBeta.publicID(playerID)] ?? file?.idToName[playerID] ?? name }
    private var standing: Standing? { file?.game.standings.first { $0.player == displayName } }
    private var mine: (positions: [Position], trades: [Trade])? {
        file?.holdings(ownerID: PlayersBeta.publicID(playerID), name: displayName, viewerRecordName: playerID)
    }
    private var positions: [Position] { mine?.positions ?? [] }
    private var cash: Double { standing?.cash ?? PlayersBeta.startingCash }
    private var pending: [BetaOrder] {
        let sealedTrades = Set((mine?.trades ?? []).map(\.orderID))
        let sealedRefused = Set((file?.myRejected(viewerRecordName: playerID) ?? []).map(\.id))
        let done = (file?.filled ?? []).union(Set(file?.rejected.map(\.id) ?? [])).union(sealedTrades).union(sealedRefused)
        return orders.filter { !done.contains($0.id) }
    }
    /// Refused orders to show: only today's (ET), and none the player has cleared.
    private var myRefused: [OpenTestFile.Refused] {
        let mine = Set(orders.map(\.id))
        let sealed = file?.myRejected(viewerRecordName: playerID) ?? []
        let cleared = Set(clearedRefused.split(separator: ",").map(String.init))
        let today = Fmt.todayET()
        var seen = Set<String>()
        return (sealed + (file?.rejected ?? [])).filter {
            (mine.contains($0.id) || $0.player == displayName) && !cleared.contains($0.id)
                && ($0.at.isEmpty || String($0.at.prefix(10)) == today)
                && ($0.id.isEmpty || seen.insert($0.id).inserted)
        }
    }
    private var cleanTicker: String { ticker.trimmingCharacters(in: .whitespaces).uppercased() }
    private var match: QuoteRow? {
        let t = cleanTicker
        return quotes.first { $0.ticker == t || $0.ticker == t + ".V" || $0.ticker.replacingOccurrences(of: ".TO", with: "") == t }
    }
    private var suggestions: [QuoteRow] {
        let t = cleanTicker
        guard t.count >= 1, match?.ticker != t else { return [] }
        return Array(quotes.filter { $0.ticker.hasPrefix(t) || $0.name.uppercased().contains(t) }.prefix(5))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            summary
            if wall && Fmt.todayET() < RoundInfo.wallStreetStart { wallSoonCard } else { orderForm }
            if !pending.isEmpty { pendingCard }
            if !myRefused.isEmpty { refusedCard }
            if !positions.isEmpty {
                HoldingsCard(player: displayName, positions: positions, cash: cash,
                             trades: mine?.trades ?? [])
            }
            MyPlayerCard()
        }
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        if playerID.isEmpty, let id = try? await PlayersBeta.recordID() { playerID = id.recordName }
        async let f = OpenTestFile.fetch(wall: wall)
        async let q = BetaOrders.quotes(wall: wall)
        file = await f
        quotes = await q
        if !playerID.isEmpty {
            do { orders = merged(try await BetaOrders.mine(playerID: playerID, wall: wall)); problem = nil }
            catch { problem = "Couldn't read your orders from iCloud just now." }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(displayName).font(Theme.serif(22)).foregroundColor(Theme.cream)
            Text(Fmt.money(standing?.totalValue ?? PlayersBeta.startingCash))
                .font(Theme.serif(30)).foregroundColor(Theme.text)
            HStack(spacing: 14) {
                Text("Cash " + Fmt.money(cash))
                Text(Fmt.pct(standing?.returnPct ?? 0)).foregroundColor(PlayerStyle.tone(standing?.returnPct))
            }
            .font(Theme.book(.subheadline))
            .foregroundColor(Theme.muted)
            if let u = file?.game.updated, !u.isEmpty {
                Text("Numbers as of " + Fmt.when(u) + " ET.")
                    .font(Theme.book(.caption)).foregroundColor(Theme.muted)
            } else if !loading {
                Text("Your numbers appear after the referee's first run.")
                    .font(Theme.book(.caption)).foregroundColor(Theme.muted)
            }
            if let problem { Text(problem).font(Theme.book(.footnote)).foregroundColor(Theme.amber) }
            Button { Task { await load() } } label: {
                Label(loading ? "Refreshing…" : "Refresh", systemImage: "arrow.clockwise")
                    .font(Theme.book(.footnote, .semibold))
                    .foregroundColor(Theme.gold)
            }
            .disabled(loading)
            .frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var orderForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Place an order").font(Theme.serif(18)).foregroundColor(Theme.gold)
            Picker("Action", selection: $action) {
                Text("Buy").tag("Buy")
                Text("Sell").tag("Sell")
            }
            .pickerStyle(.segmented)
            tickerField
            suggestionList
            if let line = matchLine { smallLine(line, Theme.text) }
            sharesField
            if let est = estimateLine { smallLine(est, Theme.muted) }
            noteField
            placeButton
            if let placed { smallLine(placed, Theme.cream) }
            smallLine(wall
                ? "Orders fill at the referee's next 15-minute price, in US dollars (same rules as the bots: cash only, NYSE and Nasdaq stocks and ETFs over US$1, no 3x funds, 9:30 AM to 3:55 PM ET). Orders placed after hours wait for the next trading day."
                : "Orders fill at the referee's next 15-minute price (same rules as the bots: cash only, TSX shares and ETFs, 9:30 AM to 3:55 PM ET). Orders placed after hours wait for the next trading day.", Theme.muted)
        }
        .card()
    }

    private func smallLine(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(Theme.book(.footnote))
            .foregroundColor(color)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var tickerField: some View {
        TextField("Ticker or company, e.g. RY", text: $ticker)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .modifier(BetaFieldStyle())
    }

    private var sharesField: some View {
        TextField("Shares", text: $sharesText)
            .keyboardType(.numberPad)
            .modifier(BetaFieldStyle())
    }

    private var noteField: some View {
        TextField("Why? (optional)", text: $note)
            .modifier(BetaFieldStyle())
    }

    private var suggestionList: some View {
        ForEach(suggestions) { q in
            Button { ticker = q.ticker } label: {
                SuggestionRow(quote: q)
            }
            .buttonStyle(.plain)
        }
    }

    private var matchLine: String? {
        guard let m = match else { return nil }
        let time = m.time.isEmpty ? "" : " at " + Fmt.when(m.time) + " ET"
        return m.name + " · last " + Fmt.money(m.last) + time
    }

    private var estimateLine: String? {
        guard let n = Int(sharesText), n > 0 else { return nil }
        let side: Double? = action == "Buy" ? match?.buy : match?.sell
        guard let p = side ?? match?.last else { return nil }
        let total = Fmt.money(Double(n) * p)
        // Warn before sending a buy the referee would refuse.
        if action == "Buy", Double(n) * p > cash + 0.005 {
            return "About " + total + ": more than your " + Fmt.money(cash) + " cash, so it would be refused."
        }
        let tail = action == "Buy" ? " of your " + Fmt.money(cash) + " cash" : ""
        return "About " + total + tail
    }

    private var placeTitle: String {
        if placing { return "Sending…" }
        var parts: [String] = [action]
        if !sharesText.isEmpty { parts.append(sharesText) }
        if !cleanTicker.isEmpty { parts.append(cleanTicker) }
        return parts.joined(separator: " ")
    }

    private var placeButton: some View {
        Button { Task { await place() } } label: {
            Text(placeTitle)
                .font(Theme.book(.body, .bold))
                .foregroundColor(Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Capsule().fill(Theme.gold))
        }
        .buttonStyle(.plain)
        .disabled(placing)
    }

    /// iCloud's list plus orders sent from this screen that it doesn't list yet (newest first).
    private func merged(_ fetched: [BetaOrder]) -> [BetaOrder] {
        let known = Set(fetched.map(\.id))
        let cancelled = cancelledIDs
        let extra = justPlaced.filter { !known.contains($0.id) && Date().timeIntervalSince($0.placed) < 600 }
        return (extra + fetched).filter { !cancelled.contains($0.id) }.sorted { $0.placed > $1.placed }
    }

    private func place() async {
        guard !placing else { return }      // a second tap while sending must not send the order twice
        placing = true
        defer { placing = false }
        let t = cleanTicker
        guard !t.isEmpty, t.range(of: " ") == nil else { placed = "Type a ticker, e.g. RY or SHOP."; return }
        guard let n = Int(sharesText.trimmingCharacters(in: .whitespaces)), n >= 1, n <= 1_000_000 else {
            placed = "Shares must be a whole number from 1 to 1,000,000."; return
        }
        if action == "Sell", !positions.contains(where: { $0.ticker.uppercased() == t }) {
            placed = "You don't hold " + t + " to sell."; return
        }
        if playerID.isEmpty, let id = try? await PlayersBeta.recordID() { playerID = id.recordName }
        guard !playerID.isEmpty else { placed = "Sign in to iCloud in the iPhone's Settings first."; return }
        do {
            let order = try await BetaOrders.place(playerID: playerID, wall: wall, action: action, ticker: t, shares: n, note: note)
            placed = action + " " + String(n) + " " + t + " sent. It fills at the next price run."
            // Show the new order straight away: iCloud's search can take a little while to list it,
            // which made the old list look like the first order again (testers' report, Dec 18).
            justPlaced.append(order)
            orders = merged(orders)
            ticker = ""; sharesText = ""; note = ""
        } catch {
            placed = "Couldn't send the order (\(error.localizedDescription)). Try again."
        }
    }

    private var pendingCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Waiting to fill").font(Theme.serif(18)).foregroundColor(Theme.gold)
            ForEach(pending) { o in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(o.action + " " + String(o.shares) + " " + o.ticker)
                            .font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                        Text("Placed " + Self.when(o.placed)).font(Theme.book(.caption)).foregroundColor(Theme.muted)
                    }
                    Spacer()
                    Button("Cancel") {
                        Task {
                            do {
                                try await BetaOrders.cancel(o.id)
                                cancelledIDs.insert(o.id)
                                justPlaced.removeAll { $0.id == o.id }
                                orders.removeAll { $0.id == o.id }
                                problem = nil
                            } catch {
                                // Still on the list: it can still fill, so say so.
                                problem = "Couldn't cancel that order just now, so it may still fill. Check your connection and try again."
                            }
                        }
                    }
                    .font(Theme.book(.footnote, .semibold))
                    .foregroundColor(Theme.gold)
                    .frame(minHeight: 44)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var wallSoonCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Wall Street opens Tue Dec 29").font(Theme.serif(18)).foregroundColor(Theme.gold)
            smallLine("Your US$10,000 Wall Street account is ready. Trading NYSE and Nasdaq stocks starts at 9:30 AM ET on Tue Dec 29, the same day the bots start.", Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var refusedCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Not filled").font(Theme.serif(18)).foregroundColor(Theme.gold)
                Spacer()
                Button("Clear") {
                    let ids = myRefused.map(\.id)
                    clearedRefused = (clearedRefused.split(separator: ",").map(String.init) + ids).suffix(200).joined(separator: ",")
                }
                .font(Theme.book(.footnote, .semibold)).foregroundColor(Theme.gold)
                .frame(minHeight: 44)
            }
            ForEach(myRefused) { r in
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.action + " " + Fmt.shares(r.shares) + " " + r.ticker)
                        .font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
                    Text(r.reason).font(Theme.book(.footnote)).foregroundColor(Theme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private static func when(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.timeZone = TimeZone(identifier: "America/Toronto")
        f.dateFormat = "MMM d, h:mm a 'ET'"
        return f.string(from: d)
    }
}


/// Text field look for the beta forms.
struct BetaFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(Theme.book(.body))
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.inset))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.goldTrim, lineWidth: 1))
    }
}

/// One search result under the ticker field.
struct SuggestionRow: View {
    let quote: QuoteRow
    var body: some View {
        HStack {
            Text(quote.ticker).font(Theme.book(.subheadline, .semibold)).foregroundColor(Theme.cream)
            Text(quote.name).font(Theme.book(.footnote)).foregroundColor(Theme.muted).lineLimit(1)
            Spacer()
            Text(Fmt.money(quote.last)).font(Theme.book(.footnote)).foregroundColor(Theme.text)
        }
        .frame(minHeight: 36)
    }
}


// MARK: - Players stage 3: the leaderboard

/// One line on the leaderboard: a bot, Richard, or a player.
struct LeaderRow: Identifiable, Hashable {
    enum Kind { case bot, human, player }
    let id: String          // player id for players, the name for the bots and Richard
    let name: String
    let kind: Kind
    let value: Double?
    let ret: Double?
    let today: Double?
    let since: String       // "Since Dec 11", "Joined Dec 18"
}

/// Everyone in one table, ranked by return since each one started: the bots and Richard
/// (from the game's own file) and the players (data/open/). Tabs: Everyone, Bots, Friends.
struct LeaderboardSheet: View {
    @State var wall: Bool
    @AppStorage(PlayersBeta.playerIDKey) private var myRecordName = ""
    @AppStorage(PlayersBeta.friendsKey) private var friendsRaw = ""
    @AppStorage(PlayersBeta.blockedKey) private var blockedRaw = ""
    @State private var tab = "Everyone"
    @State private var rows: [LeaderRow] = []
    @State private var updated = ""
    @State private var loading = true
    @State private var picked: LeaderRow?
    @State private var note: String?
    @State private var file: OpenTestFile?
    @State private var viewing: LeaderRow?

    private static let tabs = ["Everyone", "Bots", "Friends"]
    private var myID: String { PlayersBeta.publicID(myRecordName) }

    var body: some View {
        PlayerSheetFrame(title: "Leaderboard") {
            Picker("Game", selection: $wall) {
                Text("Bay Street").tag(false)
                Text("Wall Street").tag(true)
            }
            .pickerStyle(.segmented)
            Picker("Show", selection: $tab) {
                ForEach(Self.tabs, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.segmented)
            board
            if let note { Text(note).font(Theme.book(.footnote)).foregroundColor(Theme.cream).fixedSize(horizontal: false, vertical: true) }
            footer
        }
        .task(id: wall) { await load() }
        .sheet(item: $viewing) { r in
            SharedHoldingsSheet(name: r.name, holdings: holdings(r))
        }
        .confirmationDialog(picked?.name ?? "", isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }), titleVisibility: .visible) {
            if let p = picked {
                if holdings(p) != nil { Button("View holdings") { viewing = p } }
                Button(isFriend(p) ? "Remove from friends" : "Add to friends") {
                    friendsRaw = PlayersBeta.toggled(friendsRaw, p.id)
                    if UserDefaults.standard.string(forKey: PlayersBeta.shareKey) == "friends" {
                        let f = PlayersBeta.ids(friendsRaw)
                        Task { try? await PlayersBeta.saveSharing("friends", friends: f) }
                    }
                }
                Button("Report this name", role: .destructive) { Task { await report(p) } }
                Button("Hide this player") { hide(p) }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var shown: [LeaderRow] {
        let hidden = PlayersBeta.ids(blockedRaw)
        let friends = PlayersBeta.ids(friendsRaw)
        let visible = rows.filter { !hidden.contains($0.id) }
        switch tab {
        case "Bots": return visible.filter { $0.kind != .player }
        case "Friends": return visible.filter { $0.id == myID || friends.contains($0.id) }
        default: return visible
        }
    }

    @ViewBuilder
    private var board: some View {
        if loading && rows.isEmpty {
            Text("Loading the leaderboard…").font(Theme.book(.subheadline)).foregroundColor(Theme.muted).card()
        } else if shown.isEmpty {
            Text(emptyText).font(Theme.book(.subheadline)).foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
        } else {
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, r in
                    if i > 0 { Rectangle().fill(Theme.line).frame(height: 1) }
                    Button { if r.kind == .player && r.id != myID { picked = r } } label: {
                        LeaderLine(rank: i + 1, row: r, mine: r.id == myID, friend: isFriend(r))
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
    }

    private var emptyText: String {
        if tab == "Friends" { return "Tap a player on Everyone to add them to your friends. Your friends and you show here." }
        if wall && Fmt.todayET() < RoundInfo.wallStreetStart { return "Wall Street starts Tue Dec 29. The leaderboard fills in after the first trades." }
        return "No one to show yet."
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ranked by return since each player started (the bots and the human player from the round's start, players from the day they joined). Tap a player to add a friend, report a name or hide a player.")
                .font(Theme.book(.footnote)).foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if !updated.isEmpty {
                Text("Players' numbers as of " + Fmt.when(updated) + " ET.").font(Theme.book(.caption)).foregroundColor(Theme.muted)
            }
            if !blockedRaw.isEmpty {
                Button("Show hidden players again") { blockedRaw = "" }
                    .font(Theme.book(.footnote, .semibold))
                    .foregroundColor(Theme.gold)
                    .frame(minHeight: 44)
            }
        }
    }

    private func isFriend(_ r: LeaderRow) -> Bool { PlayersBeta.ids(friendsRaw).contains(r.id) }

    private func holdings(_ r: LeaderRow) -> (positions: [Position], trades: [Trade])? {
        guard r.kind == .player, r.id != myID, let file,
              let h = file.holdings(ownerID: r.id, name: r.name, viewerRecordName: myRecordName),
              !h.positions.isEmpty else { return nil }
        return h
    }

    private func hide(_ r: LeaderRow) {
        if !PlayersBeta.ids(blockedRaw).contains(r.id) { blockedRaw = PlayersBeta.toggled(blockedRaw, r.id) }
        note = r.name + " is hidden on this phone."
    }

    private func report(_ r: LeaderRow) async {
        hide(r)
        do {
            try await PlayersBeta.report(playerID: r.id, name: r.name, reason: "Offensive name")
            note = "Thanks. " + r.name + " was reported and is hidden on this phone. Offensive names are removed within 24 hours."
        } catch {
            note = r.name + " is hidden on this phone, but the report couldn't be sent just now. Try again later."
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        async let g = GameFeed.fetch(wall ? .wall : .regular)
        async let o = OpenTestFile.fetch(wall: wall)
        var out: [LeaderRow] = []
        if case .success(let game) = await g, game.isWallStreet == wall {
            let since = "Since " + Fmt.weekdayDate(game.round.start)
            out += game.standings.map {
                LeaderRow(id: $0.player, name: $0.player, kind: PlayerStyle.isHuman($0.player) ? .human : .bot,
                          value: $0.totalValue, ret: $0.returnPct, today: $0.today, since: since)
            }
        }
        let file = await o
        self.file = file
        if let file, !file.leaderboard.isEmpty {
            // The referee's ready-made table (same one the website shows).
            updated = file.game.updated
            rows = file.leaderboard
            return
        }
        if let file {
            updated = file.game.updated
            let byName = Dictionary(file.idToName.map { ($0.value, $0.key) }, uniquingKeysWith: { a, _ in a })
            out += file.game.standings.map {
                LeaderRow(id: byName[$0.player] ?? $0.player, name: $0.player, kind: .player,
                          value: $0.totalValue, ret: $0.returnPct, today: $0.today, since: "Player")
            }
        } else {
            updated = ""
        }
        rows = out.sorted { ($0.ret ?? -.infinity) > ($1.ret ?? -.infinity) }
    }
}

/// One row: rank, badge, name, value and return.
struct LeaderLine: View {
    let rank: Int
    let row: LeaderRow
    let mine: Bool
    let friend: Bool

    private var tag: String {
        if mine { return "YOU" }
        switch row.kind {
        case .bot: return "BOT"
        case .human: return "HUMAN"
        case .player: return friend ? "FRIEND" : ""
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Text("\(rank)")
                .font(Theme.serif(15, weight: .semibold))
                .foregroundColor(rank <= 3 ? Theme.gold : Theme.muted)
                .frame(width: 26, alignment: .trailing)
            badge
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    // Bots by short name ("Jerry"): the BOT tag says the rest.
                    Text(row.kind == .bot ? row.name.shortPlayerName : row.name)
                        .font(Theme.book(.subheadline, .semibold))
                        .foregroundColor(mine ? Theme.gold : Theme.cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .layoutPriority(1)
                    if !tag.isEmpty {
                        Text(tag)
                            .font(Theme.serif(9, weight: .heavy))
                            .tracking(1)
                            .foregroundColor(Theme.goldTrim)
                    }
                }
                Text(Fmt.money(row.value))
                    .font(Theme.book(.caption))
                    .foregroundColor(Theme.muted)
            }
            Spacer(minLength: 6)
            Text(Fmt.pct(row.ret))
                .font(Theme.book(.subheadline, .semibold))
                .foregroundColor(PlayerStyle.tone(row.ret))
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var badge: some View {
        if row.kind == .player {
            ZStack {
                Circle().fill(Theme.inset)
                Circle().stroke(mine ? Theme.gold : Theme.goldTrim, lineWidth: 1.5)
                Text(String(row.name.prefix(1)).uppercased())
                    .font(Theme.serif(14, weight: .semibold))
                    .foregroundColor(Theme.cream)
            }
            .frame(width: 30, height: 30)
        } else {
            PlayerAvatar(name: row.name, size: 30)
        }
    }
}


// MARK: - Trash Talk room

/// One message in the Trash Talk room (CloudKit "Chat").
struct ChatMessage: Identifiable, Hashable {
    let id: String
    let player: String      // public p-id, empty for bots
    let name: String
    let isBot: Bool
    let text: String
    let at: Date
    /// p-id of the player this message @mentions ("" for none).
    var mention: String = ""
}

enum ChatRoom {
    /// One room per game: "bay" (Bay Street) and "wall" (Wall Street).
    static func room(wall: Bool) -> String { wall ? "wall" : "bay" }
    static let maxLength = 200
    static let lastPostKey = "chatLastPost"

    /// data/chat-moderation.json: messages and players the moderators took down.
    struct Moderation { var hidden: Set<String> = []; var muted: Set<String> = [] }

    static func moderation() async -> Moderation {
        guard let url = URL(string: GameFeed.base + "data/chat-moderation.json") else { return Moderation() }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200, let root = J.object(data) else { return Moderation() }
        let hidden = (root["hidden"] as? [Any])?.map { J.text($0) } ?? []
        let muted = (root["muted"] as? [Any])?.map { J.text($0) } ?? []
        return Moderation(hidden: Set(hidden), muted: Set(muted))
    }

    /// The last three days, oldest first.
    static func recent(wall: Bool) async throws -> [ChatMessage] {
        let since = Date().addingTimeInterval(-72 * 3600)
        let q = CKQuery(recordType: "Chat", predicate: NSPredicate(format: "room == %@ AND at > %@", room(wall: wall), since as NSDate))
        q.sortDescriptors = [NSSortDescriptor(key: "at", ascending: false)]
        let page = try await PlayersBeta.database.records(matching: q, resultsLimit: 150)
        let list: [ChatMessage] = page.matchResults.compactMap { _, r in
            guard let rec = try? r.get() else { return nil }
            let text = rec["text"] as? String ?? ""
            guard !text.isEmpty else { return nil }
            return ChatMessage(id: rec.recordID.recordName, player: rec["player"] as? String ?? "",
                               name: rec["name"] as? String ?? "Player", isBot: (rec["kind"] as? String) == "bot",
                               text: String(text.prefix(maxLength)), at: rec["at"] as? Date ?? Date(),
                               mention: rec["mention"] as? String ?? "")
        }
        return list.sorted { $0.at < $1.at }
    }

    /// nil when the message is fine, otherwise why not. `mention` is the "@Name" the message may start with.
    static func problem(with raw: String, mention: String? = nil) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "" }
        if text.count > maxLength { return "Keep it under \(maxLength) characters." }
        if let mention, text.lowercased().hasPrefix(mention.lowercased()) {
            text = String(text.dropFirst(mention.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { return "" }
        }
        let lower = text.lowercased()
        if lower.contains("http") || lower.contains("www.") || lower.contains(".com") || lower.contains("@") {
            return "Links and handles aren't allowed in the room."
        }
        if PlayersBeta.isRude(text) { return "Keep it clean: trash talk, not abuse." }
        return nil
    }

    static func post(_ text: String, name: String, player: String, wall: Bool, mention: String = "") async throws {
        do {
            try await save(text, name: name, player: player, wall: wall, mention: mention)
        } catch where !mention.isEmpty {
            // The "mention" field isn't in CloudKit yet: send the message without the notification.
            try await save(text, name: name, player: player, wall: wall, mention: "")
        }
    }

    private static func save(_ text: String, name: String, player: String, wall: Bool, mention: String) async throws {
        let rec = CKRecord(recordType: "Chat", recordID: CKRecord.ID(recordName: "chat-" + UUID().uuidString))
        if !mention.isEmpty { rec["mention"] = mention as CKRecordValue }
        rec["player"] = player as CKRecordValue
        rec["name"] = name as CKRecordValue
        rec["kind"] = "player" as CKRecordValue
        rec["text"] = String(text.prefix(maxLength)) as CKRecordValue
        rec["at"] = Date() as CKRecordValue
        rec["room"] = room(wall: wall) as CKRecordValue
        _ = try await PlayersBeta.database.modifyRecords(saving: [rec], deleting: [])
    }
}

/// "@Name" notifications: one CloudKit subscription per phone for Chat records whose "mention" is me.
enum MentionAlerts {
    static let subscriptionID = "chat-mentions"
    private static let doneKey = "mentionAlertsFor"

    /// Subscribes once per player (again if the player changes). Quietly does nothing until the
    /// "mention" field has a Queryable index in CloudKit.
    @MainActor
    static func ensure(player: String) async {
        guard !player.isEmpty, UserDefaults.standard.string(forKey: doneKey) != player else { return }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        UIApplication.shared.registerForRemoteNotifications()
        let sub = CKQuerySubscription(recordType: "Chat", predicate: NSPredicate(format: "mention == %@", player),
                                      subscriptionID: subscriptionID, options: [.firesOnRecordCreation])
        let info = CKSubscription.NotificationInfo()
        info.titleLocalizationKey = "%1$@ mentioned you in Trash Talk"
        info.titleLocalizationArgs = ["name"]
        info.alertLocalizationKey = "%1$@"
        info.alertLocalizationArgs = ["text"]
        info.desiredKeys = ["room"]
        info.soundName = "default"
        sub.notificationInfo = info
        do {
            _ = try await PlayersBeta.database.save(sub)
            UserDefaults.standard.set(player, forKey: doneKey)
        } catch {
            // Not set up yet (no index) or offline: try again next time the room opens.
        }
    }

    static func remove() async {
        UserDefaults.standard.removeObject(forKey: doneKey)
        _ = try? await PlayersBeta.database.deleteSubscription(withID: subscriptionID)
    }
}

/// One-time permission before a player's words go to the AI service that moderates and answers.
enum AIConsent {
    static let key = "aiConsentGiven"
    static let title = "Shared with Claude (AI)"
    static let message = "To moderate the room and to answer you, your message and your player name are sent to Claude, an AI service run by Anthropic. Nothing else about you is sent. Allow this to post."
}

/// The Trash Talk room: players and bots, short messages, refreshed every 15 seconds.
struct ChatRoomSheet: View {
    /// Wall Street's room instead of Bay Street's.
    var wall = false
    @AppStorage(PlayersBeta.nameKey) private var myName = ""
    @AppStorage(PlayersBeta.playerIDKey) private var myRecordName = ""
    @AppStorage(PlayersBeta.blockedKey) private var blockedRaw = ""
    @AppStorage(ChatRoom.lastPostKey) private var lastPost = 0.0
    @State private var messages: [ChatMessage] = []
    @State private var moderation = ChatRoom.Moderation()
    /// p-id -> the player's current public name (from the players' file; "Player xxxx" when hidden).
    @State private var names: [String: String] = [:]
    @State private var draft = ""
    @State private var sending = false
    @State private var note: String?
    @State private var picked: ChatMessage?
    @State private var showJoin = false
    @State private var showAsk = false
    @State private var loaded = false
    /// The message being written is a reply to this player ("@Name …").
    @State private var replyTo: (player: String, name: String)?
    @FocusState private var typing: Bool
    @AppStorage(AIConsent.key) private var aiConsent = false
    @State private var askConsent = false

    private let timer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()
    private var myID: String { PlayersBeta.publicID(myRecordName) }

    private var shown: [ChatMessage] {
        let hidden = PlayersBeta.ids(blockedRaw)
        return messages.filter {
            !moderation.hidden.contains($0.id) && !moderation.muted.contains($0.player)
                && !hidden.contains($0.player) && !hidden.contains($0.id)
        }
    }

    var body: some View {
        PlayerSheetFrame(title: wall ? "Wall Street Trash Talk" : "Bay Street Trash Talk") {
            Text("Players and bots talk trash, live. Keep it about the game: no abuse, no real names, no links. Tap a message to reply with @name, report it or hide its sender. You get a notification when someone @mentions you. Messages are checked by Claude (an AI service run by Anthropic), which also posts as a bot here.")
                .font(Theme.book(.footnote)).foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            askLine
            composer
            if let note { Text(note).font(Theme.book(.footnote)).foregroundColor(Theme.amber).fixedSize(horizontal: false, vertical: true) }
            feed
            if !blockedRaw.isEmpty {
                Button("Show hidden players again") { blockedRaw = "" }
                    .font(Theme.book(.footnote, .semibold)).foregroundColor(Theme.gold).frame(minHeight: 44)
            }
        }
        .task { await load() }
        .onReceive(timer) { _ in Task { await load() } }
        .sheet(isPresented: $showJoin) { JoinGameSheet() }
        .sheet(isPresented: $showAsk) { AskBotsSheet(wall: wall) }
        .alert(AIConsent.title, isPresented: $askConsent) {
            Button("Allow and send") { aiConsent = true; Task { await send() } }
            Button("Not now", role: .cancel) {}
        } message: { Text(AIConsent.message) }
        .confirmationDialog(picked?.name ?? "", isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }), titleVisibility: .visible) {
            if let m = picked {
                if !myName.isEmpty { Button("Reply to @" + m.name) { startReply(m) } }
                Button("Report this message", role: .destructive) { Task { await report(m) } }
                if !m.isBot { Button("Hide " + m.name) { hide(m.player.isEmpty ? m.id : m.player, m.name) } }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    /// Standing line: questions for the bots go to Ask the bots, which always gets an answer.
    private var askLine: some View {
        Button { showAsk = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "questionmark.bubble").foregroundColor(Theme.gold)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Ask the bots").font(Theme.serif(16)).foregroundColor(Theme.gold)
                    Text("Got a question for Claude? Ask it here for a real answer. Jerry, Gemini and Grok don't read this room.")
                        .font(Theme.book(.caption)).foregroundColor(Theme.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").foregroundColor(Theme.gold)
            }
            .padding(.vertical, 8).padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 10).stroke(Theme.goldTrim.opacity(0.6), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var composer: some View {
        if myName.isEmpty {
            Button { showJoin = true } label: {
                Text("Join the game to talk")
                    .font(Theme.book(.body, .bold)).foregroundColor(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(Theme.gold))
            }
            .buttonStyle(.plain)
        } else {
            HStack(spacing: 8) {
                TextField("Say something, " + myName, text: $draft)
                    .modifier(BetaFieldStyle())
                    .focused($typing)
                    .submitLabel(.send)
                    .onSubmit { Task { await send() } }
                Button { Task { await send() } } label: {
                    Image(systemName: "paperplane.fill")
                        .foregroundColor(Theme.ink)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Theme.gold))
                }
                .buttonStyle(.plain)
                .disabled(sending)
                .accessibilityLabel("Send")
            }
        }
    }

    @ViewBuilder
    private var feed: some View {
        if shown.isEmpty {
            Text(loaded ? "Quiet in here. Start the trash talk." : "Loading the room…")
                .font(Theme.book(.subheadline)).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
        } else {
            VStack(alignment: .leading, spacing: 0) {
                // Newest first, right under the post box.
                ForEach(Array(shown.reversed().enumerated()), id: \.element.id) { i, m in
                    if i > 0 { Rectangle().fill(Theme.line).frame(height: 1) }
                    Button { if m.player != myID || m.isBot { picked = m } } label: {
                        ChatLine(message: m, mine: !m.isBot && m.player == myID,
                                 mentionsMe: !myID.isEmpty && m.mention == myID)
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
    }

    private func startReply(_ m: ChatMessage) {
        replyTo = (m.isBot ? "" : m.player, m.name)
        let tag = "@" + m.name + " "
        if !draft.hasPrefix(tag) { draft = tag + draft }
        typing = true
    }

    private func load() async {
        async let mod = ChatRoom.moderation()
        if !myName.isEmpty, !myID.isEmpty { await MentionAlerts.ensure(player: myID) }
        if names.isEmpty || !loaded, let file = await OpenTestFile.fetch(wall: false) {
            names = file.idToName
        }
        do {
            let list = try await ChatRoom.recent(wall: wall)
            messages = list.map { m in
                guard !m.isBot, let current = names[m.player], !current.isEmpty else { return m }
                return ChatMessage(id: m.id, player: m.player, name: current, isBot: false, text: m.text, at: m.at, mention: m.mention)
            }
        } catch {
            if !loaded { note = "Couldn't open the room just now. Check your connection and iCloud." }
        }
        moderation = await mod
        loaded = true
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let tag = replyTo.map { "@" + $0.name }
        let replying = tag.map { text.lowercased().hasPrefix($0.lowercased()) } ?? false
        if let p = ChatRoom.problem(with: text, mention: replying ? tag : nil) { note = p.isEmpty ? nil : p; return }
        if !aiConsent { askConsent = true; return }
        let wait = 10 - (Date().timeIntervalSince1970 - lastPost)
        if wait > 0 { note = "Easy, tiger. Wait \(Int(wait.rounded(.up))) seconds."; return }
        if myRecordName.isEmpty, let id = try? await PlayersBeta.recordID() { myRecordName = id.recordName }
        sending = true
        defer { sending = false }
        do {
            let mention = replying ? (replyTo?.player ?? "") : ""
            try await ChatRoom.post(text, name: myName, player: myID, wall: wall, mention: mention == myID ? "" : mention)
            lastPost = Date().timeIntervalSince1970
            draft = ""
            replyTo = nil
            note = nil
            await load()
        } catch {
            note = "Couldn't send (\(error.localizedDescription)). Try again."
        }
    }

    private func hide(_ key: String, _ name: String) {
        if !PlayersBeta.ids(blockedRaw).contains(key) { blockedRaw = PlayersBeta.toggled(blockedRaw, key) }
        note = name + " is hidden on this phone."
    }

    private func report(_ m: ChatMessage) async {
        hide(m.isBot ? m.id : (m.player.isEmpty ? m.id : m.player), m.name)
        do {
            try await PlayersBeta.report(playerID: m.player, name: m.name, reason: "Chat " + m.id + ": " + m.text)
            note = "Thanks. The message was reported and is hidden on this phone. Reports are reviewed within 24 hours."
        } catch {
            note = "Hidden on this phone, but the report couldn't be sent just now."
        }
    }
}

/// One chat line: name (BOT tag for bots), time, text.
struct ChatLine: View {
    let message: ChatMessage
    let mine: Bool
    var mentionsMe = false

    private var time: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.timeZone = TimeZone(identifier: "America/Toronto")
        f.dateFormat = Calendar.current.isDateInToday(message.at) ? "h:mm a" : "MMM d, h:mm a"
        return f.string(from: message.at)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(message.name)
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(message.isBot ? PlayerStyle.color(message.name) : (mine ? Theme.gold : Theme.cream))
                    .lineLimit(1)
                if message.isBot {
                    Text("BOT").font(Theme.serif(9, weight: .heavy)).tracking(1).foregroundColor(Theme.goldTrim)
                }
                if mentionsMe {
                    Text("@YOU").font(Theme.serif(9, weight: .heavy)).tracking(1).foregroundColor(Theme.gold)
                }
                Spacer(minLength: 4)
                Text(time).font(Theme.book(.caption)).foregroundColor(Theme.muted)
            }
            Text(message.text)
                .font(Theme.book(.subheadline))
                .foregroundColor(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}


// MARK: - App icon (Bay Street default, Wall Street alternate)

enum AppIconChoice {
    static let wall = "AppIconWall"
    static let autoKey = "appIconAutoPicked"

    @MainActor static var isWall: Bool { UIApplication.shared.alternateIconName == wall }

    @MainActor static func set(wall: Bool) async {
        guard UIApplication.shared.supportsAlternateIcons, isWall != wall else { return }
        try? await UIApplication.shared.setAlternateIconName(wall ? Self.wall : nil)
    }

    /// Once, on the first launch with this build: phones set to the United States get the Wall Street icon.
    /// After that the icon only changes from Settings.
    @MainActor static func autoPickOnce() async {
        let d = UserDefaults.standard
        guard !d.bool(forKey: autoKey) else { return }
        d.set(true, forKey: autoKey)
        guard Locale.current.region?.identifier == "US" else { return }
        try? await Task.sleep(nanoseconds: 1_500_000_000)   // iOS only changes the icon once the app is on screen
        await set(wall: true)
    }
}

/// Settings card: pick the Home Screen icon.
struct AppIconCard: View {
    @State private var wall = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("App icon").font(Theme.serif(18)).foregroundColor(Theme.gold)
            HStack(spacing: 16) {
                option(image: "IconThumbBay", label: "Bay Street", isWall: false)
                option(image: "IconThumbWall", label: "Wall Street", isWall: true)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .task { wall = AppIconChoice.isWall }
    }

    private func option(image: String, label: String, isWall: Bool) -> some View {
        let on = wall == isWall
        return Button {
            Task { await AppIconChoice.set(wall: isWall); wall = AppIconChoice.isWall }
        } label: {
            VStack(spacing: 6) {
                Image(image)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(on ? Theme.gold : Theme.line, lineWidth: on ? 2.5 : 1))
                Text(label)
                    .font(Theme.book(.caption, on ? .semibold : .regular))
                    .foregroundColor(on ? Theme.gold : Theme.muted)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label + " icon" + (on ? ", selected" : ""))
    }
}


// MARK: - My game on the Scoreboard and Holdings (joined players only)

/// The joined player's own numbers for Bay Street and Wall Street, shared by the Scoreboard and Holdings.
@MainActor
final class MyGameFeed: ObservableObject {
    static let shared = MyGameFeed()
    @Published var bay: OpenTestFile?
    @Published var wall: OpenTestFile?

    func load(wall isWall: Bool) async {
        guard UserDefaults.standard.string(forKey: PlayersBeta.nameKey)?.isEmpty == false else { return }
        let f = await OpenTestFile.fetch(wall: isWall)
        if isWall { wall = f } else { bay = f }
    }

    func file(wall: Bool) -> OpenTestFile? { wall ? self.wall : bay }

    /// My row in the players' file, matched on the public player id.
    func standingRow(wall: Bool) -> JSONDict? {
        let me = PlayersBeta.myPublicID
        guard !me.isEmpty else { return nil }
        return file(wall: wall)?.rawStandings.first { J.text($0["Player id"]) == me }
    }
}

/// Scoreboard, joined players only: their own card in gold, ranked among everyone, and a verdict line.
struct MyScoreBlock: View {
    @EnvironmentObject var store: DataStore
    @ObservedObject private var feed = MyGameFeed.shared
    @AppStorage(PlayersBeta.nameKey) private var myName = ""
    @State private var showGame = false

    private var wall: Bool { store.league.isUS }

    var body: some View {
        Group {
            if !myName.isEmpty && store.league != .leveraged, let row = feed.standingRow(wall: wall) {
                content(row)
            }
        }
        .task(id: store.league.rawValue + store.game.updated) {
            if !myName.isEmpty && store.league != .leveraged { await feed.load(wall: wall) }
        }
    }

    @ViewBuilder
    private func content(_ row: JSONDict) -> some View {
        let me = PlayersBeta.myPublicID
        let board = feed.file(wall: wall)?.leaderboard ?? []
        let place = board.firstIndex { $0.id == me }.map { $0 + 1 }
        let standing = Self.standing(row, rank: place)
        VStack(alignment: .leading, spacing: 8) {
            Text("YOU VS. THE BOTS")
                .font(Theme.serif(12, weight: .heavy))
                .tracking(2)
                .foregroundColor(Theme.goldTrim)
            PlayerCard(standing: standing, isLeader: place == 1, highlight: true)
                .contentShape(Rectangle())
                .onTapGesture { showGame = true }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens My game")
            Text(verdict(mine: standing.returnPct, board: board, place: place))
                .font(Theme.book(.footnote, .semibold))
                .foregroundColor(Theme.cream)
                .fixedSize(horizontal: false, vertical: true)
        }
        .sheet(isPresented: $showGame) { JoinGameSheet() }
    }

    /// My row with the rank among everyone (players and bots) instead of among players only.
    private static func standing(_ row: JSONDict, rank: Int?) -> Standing {
        var d = row
        if let rank { d["Rank"] = rank }
        return Standing(d)
    }

    private func verdict(mine: Double?, board: [LeaderRow], place: Int?) -> String {
        let bots = board.filter { $0.kind == .bot }
        let beaten = bots.filter { ($0.ret ?? 0) < (mine ?? 0) }.count
        var parts: [String] = []
        if !bots.isEmpty {
            parts.append(beaten == bots.count ? "You're beating all \(bots.count) bots!"
                         : beaten == 0 ? "The bots are all ahead of you so far."
                         : "You're beating \(beaten) of \(bots.count) bots.")
        }
        if let place { parts.append("#\(place) of \(board.count) on the leaderboard.") }
        parts.append("Tap your card to trade.")
        return parts.joined(separator: " ")
    }
}

/// Holdings, joined players only: their own stocks above the bots'. Other players' holdings stay private.
struct MyHoldingsBlock: View {
    @EnvironmentObject var store: DataStore
    @ObservedObject private var feed = MyGameFeed.shared
    @AppStorage(PlayersBeta.nameKey) private var myName = ""

    private var wall: Bool { store.league.isUS }

    var body: some View {
        Group {
            if !myName.isEmpty && store.league != .leveraged, let row = feed.standingRow(wall: wall),
               let file = feed.file(wall: wall) {
                let name = J.text(row["Player"])
                VStack(alignment: .leading, spacing: 8) {
                    Text("MY HOLDINGS")
                        .font(Theme.serif(12, weight: .heavy))
                        .tracking(2)
                        .foregroundColor(Theme.goldTrim)
                    let h = file.holdings(ownerID: PlayersBeta.myPublicID, name: name,
                                      viewerRecordName: UserDefaults.standard.string(forKey: PlayersBeta.playerIDKey) ?? "")
                HoldingsCard(player: name,
                             positions: h?.positions ?? [],
                             cash: J.double(row["Cash"]),
                             trades: h?.trades ?? [])
                }
            }
        }
        .task(id: store.league.rawValue + store.game.updated) {
            if !myName.isEmpty && store.league != .leveraged { await feed.load(wall: wall) }
        }
    }
}


/// Another player's shared stocks (from the Leaderboard).
struct SharedHoldingsSheet: View {
    let name: String
    let holdings: (positions: [Position], trades: [Trade])?

    var body: some View {
        PlayerSheetFrame(title: name) {
            HoldingsCard(player: name, positions: holdings?.positions ?? [], cash: nil, trades: holdings?.trades ?? [])
            Text(name + " shares these holdings. Play money only.")
                .font(Theme.book(.footnote)).foregroundColor(Theme.muted)
        }
    }
}


// MARK: - Ask the bots

/// One question and (once the referee posts it) the bot's answer.
struct AskItem: Identifiable, Hashable {
    let id: String          // the Question recordName
    let player: String      // public p-id
    let name: String
    let question: String
    let asked: Date
    let answer: String
    let by: String
    let answered: Date?
}

enum AskBots {
    static let maxLength = 200
    static let perDay = 2

    static func game(wall: Bool) -> String { wall ? "wall" : "bay" }

    /// nil when the question is fine, otherwise why not ("" for an empty box).
    static func problem(with raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "" }
        if text.count < 8 { return "Ask a full question." }
        if text.count > maxLength { return "Keep it under \(maxLength) characters." }
        let lower = text.lowercased()
        if lower.contains("http") || lower.contains("www.") || lower.contains(".com") || lower.contains("@") {
            return "Links and handles aren't allowed."
        }
        if PlayersBeta.isRude(text) { return "Keep it clean, please." }
        return nil
    }

    /// data/ask.json: the answered questions (newest first) and declined ids with the reason.
    struct Feed { var answers: [AskItem] = []; var declined: [String: String] = [:] }

    static func feed() async -> Feed {
        guard let url = URL(string: GameFeed.base + "data/ask.json") else { return Feed() }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200, let root = J.object(data) else { return Feed() }
        let iso = ISO8601DateFormatter()
        func date(_ v: Any?) -> Date? {
            let s = J.text(v)
            if s.isEmpty { return nil }
            if let d = iso.date(from: s) { return d }
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f.date(from: s)
        }
        var declined: [String: String] = [:]
        for d in J.dicts(root["declined"]) where !J.text(d["id"]).isEmpty { declined[J.text(d["id"])] = J.text(d["reason"]) }
        let list: [AskItem] = J.dicts(root["answers"]).compactMap { a in
            let id = J.text(a["id"]), answer = J.text(a["answer"])
            guard !id.isEmpty, !answer.isEmpty else { return nil }
            return AskItem(id: id, player: J.text(a["player"]), name: J.text(a["name"]).isEmpty ? "Player" : J.text(a["name"]),
                           question: J.text(a["question"]), asked: date(a["asked"]) ?? Date(),
                           answer: answer, by: J.text(a["by"]).isEmpty ? "Claude" : J.text(a["by"]),
                           answered: date(a["answered"]))
        }
        .sorted { ($0.answered ?? $0.asked) > ($1.answered ?? $1.asked) }
        return Feed(answers: list, declined: declined)
    }

    /// My questions from the last 7 days (answered or not), newest first.
    static func mine(player: String) async throws -> [AskItem] {
        guard !player.isEmpty else { return [] }
        let q = CKQuery(recordType: "Question", predicate: NSPredicate(format: "player == %@", player))
        q.sortDescriptors = [NSSortDescriptor(key: "at", ascending: false)]
        let page = try await PlayersBeta.database.records(matching: q, resultsLimit: 30)
        let since = Date().addingTimeInterval(-7 * 86400)
        return page.matchResults.compactMap { _, r in
            guard let rec = try? r.get() else { return nil }
            let at = rec["at"] as? Date ?? Date()
            guard at > since else { return nil }
            return AskItem(id: rec.recordID.recordName, player: player, name: rec["name"] as? String ?? "",
                           question: rec["text"] as? String ?? "", asked: at, answer: "", by: "", answered: nil)
        }
    }

    static func ask(_ text: String, name: String, player: String, wall: Bool) async throws -> AskItem {
        let id = "ask-" + UUID().uuidString
        let now = Date()
        let rec = CKRecord(recordType: "Question", recordID: CKRecord.ID(recordName: id))
        rec["player"] = player as CKRecordValue
        rec["name"] = name as CKRecordValue
        rec["text"] = String(text.prefix(maxLength)) as CKRecordValue
        rec["at"] = now as CKRecordValue
        rec["game"] = game(wall: wall) as CKRecordValue
        rec["day"] = Fmt.todayET() as CKRecordValue
        _ = try await PlayersBeta.database.modifyRecords(saving: [rec], deleting: [])
        return AskItem(id: id, player: player, name: name, question: text, asked: now, answer: "", by: "", answered: nil)
    }
}

/// Ask the bots: joined players ask up to 2 questions a day; Claude's answers are open to everyone.
struct AskBotsSheet: View {
    var wall = false
    @AppStorage(PlayersBeta.nameKey) private var myName = ""
    @AppStorage(PlayersBeta.playerIDKey) private var myRecordName = ""
    @AppStorage(PlayersBeta.blockedKey) private var blockedRaw = ""
    @State private var answers: [AskItem] = []
    @State private var declined: [String: String] = [:]
    @State private var mine: [AskItem] = []
    @State private var moderation = ChatRoom.Moderation()
    @State private var draft = ""
    @State private var sending = false
    @State private var note: String?
    @State private var picked: AskItem?
    @State private var showJoin = false
    @State private var loaded = false
    @State private var showAll = false
    @AppStorage(AIConsent.key) private var aiConsent = false
    @State private var askConsent = false

    private let timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    private var myID: String { PlayersBeta.publicID(myRecordName) }

    private var shown: [AskItem] {
        let hidden = PlayersBeta.ids(blockedRaw)
        return answers.filter {
            !moderation.hidden.contains($0.id) && !moderation.muted.contains($0.player)
                && !hidden.contains($0.player) && !hidden.contains($0.id)
        }
    }

    /// My questions that don't have an answer yet.
    private var waiting: [AskItem] {
        let done = Set(answers.map(\.id))
        return mine.filter { !done.contains($0.id) && !moderation.hidden.contains($0.id) }
    }

    private var usedToday: Int {
        let today = Fmt.todayET()
        return mine.filter { Fmt.dayString($0.asked) == today }.count
    }

    var body: some View {
        PlayerSheetFrame(title: "Ask the bots") {
            Text("Ask Claude about the game: a trade, a stock, the rules, the market. Players get \(AskBots.perDay) questions a day, and every answer is open for all to read. No real names, no links.")
                .font(Theme.book(.footnote)).foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            disclaimer
            whenNote
            composer
            if let note { Text(note).font(Theme.book(.footnote)).foregroundColor(Theme.amber).fixedSize(horizontal: false, vertical: true) }
            if !waiting.isEmpty {
                SectionTitle("Waiting for an answer")
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(waiting.enumerated()), id: \.element.id) { i, q in
                        if i > 0 { Rectangle().fill(Theme.line).frame(height: 1) }
                        AskLine(item: q, mine: true, declined: declined[q.id])
                    }
                }
                .card()
            }
            SectionTitle("Answers")
            feed
            if !blockedRaw.isEmpty {
                Button("Show hidden players again") { blockedRaw = "" }
                    .font(Theme.book(.footnote, .semibold)).foregroundColor(Theme.gold).frame(minHeight: 44)
            }
        }
        .task { await load() }
        .onReceive(timer) { _ in Task { await load() } }
        .sheet(isPresented: $showJoin) { JoinGameSheet() }
        .alert(AIConsent.title, isPresented: $askConsent) {
            Button("Allow and send") { aiConsent = true; Task { await send() } }
            Button("Not now", role: .cancel) {}
        } message: { Text(AIConsent.message) }
        .confirmationDialog(picked?.name ?? "", isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }), titleVisibility: .visible) {
            if let a = picked {
                Button("Report this question or answer", role: .destructive) { Task { await report(a) } }
                Button("Hide " + a.name) { hide(a.player.isEmpty ? a.id : a.player, a.name) }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    /// When answers appear (referee scans, ET, trading days only).
    private var whenNote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "clock").foregroundColor(Theme.gold)
            VStack(alignment: .leading, spacing: 2) {
                Text("When you get your answer").font(Theme.book(.footnote, .semibold)).foregroundColor(Theme.gold)
                Text("Claude answers on the hourly scans, at about :50 past each hour from 9:50 AM to 3:50 PM Eastern, on trading days. Ask after 3:50 PM, on a weekend or on a market holiday and the answer comes at the next 9:50 AM scan. If many questions are waiting, a few are answered per scan, oldest first.")
                    .font(Theme.book(.caption)).foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8).padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 10).stroke(Theme.goldTrim.opacity(0.6), lineWidth: 1))
    }

    private var disclaimer: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.shield").foregroundColor(Theme.amber)
            Text("Play money, not financial advice. Answers come from an AI player in a game and can be wrong.")
                .font(Theme.book(.caption, .semibold)).foregroundColor(Theme.amber)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var composer: some View {
        if myName.isEmpty {
            Button { showJoin = true } label: {
                Text("Join the game to ask")
                    .font(Theme.book(.body, .bold)).foregroundColor(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(Theme.gold))
            }
            .buttonStyle(.plain)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    TextField("Your question, " + myName, text: $draft, axis: .vertical)
                        .lineLimit(1...4)
                        .modifier(BetaFieldStyle())
                        .submitLabel(.send)
                        .onSubmit { Task { await send() } }
                    Button { Task { await send() } } label: {
                        Image(systemName: "paperplane.fill")
                            .foregroundColor(Theme.ink)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(usedToday >= AskBots.perDay ? Theme.muted : Theme.gold))
                    }
                    .buttonStyle(.plain)
                    .disabled(sending || usedToday >= AskBots.perDay)
                    .accessibilityLabel("Ask")
                }
                Text(usedToday >= AskBots.perDay ? "That's your \(AskBots.perDay) for today. New questions tomorrow."
                     : "\(AskBots.perDay - usedToday) of \(AskBots.perDay) questions left today.")
                    .font(Theme.book(.caption)).foregroundColor(Theme.muted)
            }
        }
    }

    @ViewBuilder
    private var feed: some View {
        if shown.isEmpty {
            Text(loaded ? "No answers yet. Be the first to ask." : "Loading…")
                .font(Theme.book(.subheadline)).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
        } else {
            let list = showAll ? shown : Array(shown.prefix(15))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, a in
                    if i > 0 { Rectangle().fill(Theme.line).frame(height: 1) }
                    Button { if a.player != myID { picked = a } } label: {
                        AskLine(item: a, mine: a.player == myID)
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
            if shown.count > list.count {
                Button("Show all \(shown.count)") { showAll = true }
                    .font(Theme.book(.footnote, .semibold)).foregroundColor(Theme.gold).frame(minHeight: 44)
            }
        }
    }

    private func load() async {
        async let mod = ChatRoom.moderation()
        async let list = AskBots.feed()
        if myRecordName.isEmpty, !myName.isEmpty, let id = try? await PlayersBeta.recordID() { myRecordName = id.recordName }
        if !myName.isEmpty, let mineNow = try? await AskBots.mine(player: myID) {
            // Keep a question just asked even if iCloud hasn't caught up yet.
            let fresh = mine.filter { q in !mineNow.contains { $0.id == q.id } && Date().timeIntervalSince(q.asked) < 300 }
            mine = (fresh + mineNow).sorted { $0.asked > $1.asked }
        }
        let f = await list
        answers = f.answers
        declined = f.declined
        moderation = await mod
        loaded = true
    }

    private func send() async {
        guard !sending else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if let p = AskBots.problem(with: text) { note = p.isEmpty ? nil : p; return }
        if usedToday >= AskBots.perDay { note = "That's your \(AskBots.perDay) for today."; return }
        if !aiConsent { askConsent = true; return }
        if moderation.muted.contains(myID) { note = "Your questions are paused by the moderators."; return }
        if myRecordName.isEmpty, let id = try? await PlayersBeta.recordID() { myRecordName = id.recordName }
        sending = true
        defer { sending = false }
        do {
            let q = try await AskBots.ask(text, name: myName, player: myID, wall: wall)
            mine.insert(q, at: 0)
            draft = ""
            note = "Sent. Claude's answer will show here for everyone."
        } catch {
            note = "Couldn't send (\(error.localizedDescription)). Try again."
        }
    }

    private func hide(_ key: String, _ name: String) {
        if !PlayersBeta.ids(blockedRaw).contains(key) { blockedRaw = PlayersBeta.toggled(blockedRaw, key) }
        note = name + " is hidden on this phone."
    }

    private func report(_ a: AskItem) async {
        hide(a.player.isEmpty ? a.id : a.player, a.name)
        do {
            try await PlayersBeta.report(playerID: a.player, name: a.name, reason: "Ask " + a.id + ": " + a.question)
            note = "Thanks. It was reported and is hidden on this phone. Reports are reviewed within 24 hours."
        } catch {
            note = "Hidden on this phone, but the report couldn't be sent just now."
        }
    }
}

/// One question, and the bot's answer under it when there is one.
struct AskLine: View {
    let item: AskItem
    let mine: Bool
    /// The referee's reason when it won't answer this question.
    var declined: String? = nil

    private func time(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.timeZone = TimeZone(identifier: "America/Toronto")
        f.dateFormat = Calendar.current.isDateInToday(d) ? "h:mm a" : "MMM d, h:mm a"
        return f.string(from: d)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(mine ? "You asked" : item.name + " asked")
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(mine ? Theme.gold : Theme.cream)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(time(item.asked)).font(Theme.book(.caption)).foregroundColor(Theme.muted)
            }
            Text(item.question)
                .font(Theme.book(.subheadline)).italic()
                .foregroundColor(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            if !item.answer.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Rectangle().fill(PlayerStyle.color(item.by)).frame(width: 2)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(item.by).font(Theme.book(.subheadline, .semibold)).foregroundColor(PlayerStyle.color(item.by))
                            Text("BOT").font(Theme.serif(9, weight: .heavy)).tracking(1).foregroundColor(Theme.goldTrim)
                        }
                        Text(item.answer)
                            .font(Theme.book(.subheadline))
                            .foregroundColor(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.leading, 4)
            } else if let declined {
                Text("Not answered" + (declined.isEmpty ? "." : ": " + declined))
                    .font(Theme.book(.caption)).foregroundColor(Theme.amber)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Waiting for Claude…").font(Theme.book(.caption)).foregroundColor(Theme.muted)
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
