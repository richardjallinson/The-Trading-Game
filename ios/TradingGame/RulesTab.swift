import SwiftUI
import AuthenticationServices
import CloudKit

/// The contest rules, the players, and where the numbers come from.
struct RulesTab: View {
    @EnvironmentObject var store: DataStore
    @AppStorage(PlayersBeta.unlockedKey) private var betaUnlocked = false
    @State private var versionTaps = 0

    private var round: RoundInfo { store.game.round }

    private var rules: [String] {
        let early = round.days.filter { TSXCalendar.earlyCloses.contains($0) }
        var roundRule = "Each round is 10 TSX trading days, and the next round starts on the very next trading day. Weekends and market holidays are skipped. "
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
                // Seven taps reveal the hidden "Players beta" switch (owner testing only).
                .contentShape(Rectangle())
                .onTapGesture {
                    versionTaps += 1
                    if versionTaps >= 7 { betaUnlocked.toggle(); versionTaps = 0 }
                }
            if betaUnlocked { PlayersBetaCard() }
            AppearanceCard()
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
                Text("From Tue Dec 15 a second game runs alongside the regular one. Each bot gets a separate $10,000 that can only hold the TSX 2x leveraged and inverse ETFs HOU/HOD (crude oil), CNDU/CNDD (TSX 60, formerly HXU/HXD) and SPXU/SPXD (S&P 500, formerly HSU/HSD), or cash. The same hours, cutoff and logging rules apply, and the scores are kept apart from the regular game. Use the Wall Street | Bay Street | Leveraged switch at the top of any page to see either game; alerts say which game they're about. Besides the TSX, the Leveraged game has a second benchmark: what $10,000 would be worth just holding CNDU (2x TSX 60) from the start.")
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card()

            VStack(alignment: .leading, spacing: 8) {
                Text("Bots vs. Wall Street")
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
                Text("A third game on the switch (Wall Street), from Tue Dec 29: every bot and Richard get a separate US$10,000 to trade NYSE and Nasdaq stocks and ETFs. Cash only: no shorts, options, margin or OTC stocks, nothing under US$1 or trading under US$1 million a day, and no 3x funds (2x is fine). Every trade is logged at decision time with a time-stamped quote; scans at :45 each hour from 9:45 AM, last trade 3:55 PM ET. Benchmarks: the S&P 500 and holding QQQ (Nasdaq 100). Amounts in this game are US dollars.")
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
                Text(Trust.line + " No real money is traded. The app has no accounts, collects no personal data and has no ads.")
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
                Text("Version \(appVersion) · \(Site.buildName)")
                    .font(Theme.book(.caption))
                    .foregroundColor(Theme.muted)
                    // Seven taps here work too (same as the gold line at the top).
                    .contentShape(Rectangle())
                    .onTapGesture {
                        versionTaps += 1
                        if versionTaps >= 7 { betaUnlocked.toggle(); versionTaps = 0 }
                    }
                if betaUnlocked {
                    Text("Players beta is unlocked: its switch is at the top of Settings.")
                        .font(Theme.book(.caption))
                        .foregroundColor(Theme.gold)
                }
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
    static let line = "Paper money only. Not investment advice. Not affiliated with OpenAI, Google, xAI or Anthropic, or with the Toronto Stock Exchange."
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
                        "AI players each manage $10,000 of pretend Canadian dollars on the Toronto Stock Exchange and try to finish a round with the most money. You watch, follow every trade and pick a winner.",
                        "TSX-listed shares and ETFs, including 2x leveraged and inverse ETFs, plus TSX Venture Exchange stocks from Mon Dec 14. Cash only: no margin, no short selling of shares, no options, no commissions.",
                        "Venture safeguards: at least C$100,000 traded per day on average over the last 20 trading days and a price of at least C$0.10; buys at the ask and sells at the bid (or last price +1% / -1% when no bid/ask is shown); at most 25% of an account in any one Venture stock. CSE stocks are not allowed."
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
                        "Each round is 10 TSX trading days, and the next round starts on the very next trading day. Weekends and market holidays are skipped.",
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


// MARK: - Players beta (hidden; owner testing only)

/// Stage 1 of "anyone can play": Sign in with Apple, pick a player name, get C$10,000 play money.
/// Hidden until the version line in Settings is tapped seven times, and off by default.
/// With the switch off, nothing in the app changes. Test players are CloudKit "Player" records
/// with env "test", kept apart from the Regular and Leveraged games (Alert and Vote are never touched).
enum PlayersBeta {
    static let unlockedKey = "playersBetaUnlocked"
    static let onKey = "playersBeta"
    static let appleUserKey = "playersBetaAppleUser"
    static let nameKey = "playersBetaName"
    static let joinedKey = "playersBetaJoined"
    static let playerIDKey = "playersBetaPlayerID"
    static let env = "test"
    static let startingCash = 10_000.0
    static var database: CKDatabase { CKContainer(identifier: InstantAlerts.containerID).publicCloudDatabase }

    static var isOn: Bool { UserDefaults.standard.bool(forKey: onKey) }

    /// Names players can't take: the bots and the original human player.
    static let reserved = ["claude", "claude (ai)", "jerry", "jerry (chatgpt)", "chatgpt", "gemini", "grok",
                           "richard", "human", "referee", "admin", "tsx", "s&p/tsx composite"]

    /// nil when the name is fine, otherwise what's wrong with it.
    static func problem(with raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.count < 2 || name.count > 20 { return "Use 2 to 20 characters." }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " .-_'"))
        if name.unicodeScalars.contains(where: { !allowed.contains($0) }) { return "Use letters, numbers, spaces, dots, dashes or apostrophes." }
        if reserved.contains(name.lowercased()) { return "That name belongs to a player already in the game." }
        return nil
    }

    static func recordID() async throws -> CKRecord.ID {
        let me = try await CKContainer(identifier: InstantAlerts.containerID).userRecordID()
        return CKRecord.ID(recordName: "player-" + me.recordName)
    }

    /// True when another test player already has this name (case-insensitive).
    static func nameTaken(_ name: String, except mine: CKRecord.ID) async throws -> Bool {
        let query = CKQuery(recordType: "Player", predicate: NSPredicate(format: "nameKey == %@", name.lowercased()))
        let page = try await database.records(matching: query, resultsLimit: 5)
        return page.matchResults.contains { $0.0 != mine }
    }

    /// Creates or updates this person's Player record.
    static func join(name: String, appleUser: String) async throws {
        let id = try await recordID()
        if try await nameTaken(name, except: id) { throw JoinError.nameTaken }
        let record = (try? await database.record(for: id)) ?? CKRecord(recordType: "Player", recordID: id)
        record["name"] = name as CKRecordValue
        record["nameKey"] = name.lowercased() as CKRecordValue
        if record["joined"] == nil { record["joined"] = Date() as CKRecordValue }
        record["env"] = env as CKRecordValue
        if record["status"] == nil { record["status"] = "active" as CKRecordValue }
        record["appleUser"] = appleUser as CKRecordValue
        let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        if let r = result.saveResults[id], case .failure(let e) = r { throw e }
        let d = UserDefaults.standard
        d.set(name, forKey: nameKey)
        d.set(appleUser, forKey: appleUserKey)
        d.set((record["joined"] as? Date) ?? Date(), forKey: joinedKey)
        d.set(id.recordName, forKey: playerIDKey)
    }

    enum JoinError: Error { case nameTaken }

    static func signOut() {
        let d = UserDefaults.standard
        d.removeObject(forKey: nameKey)
        d.removeObject(forKey: appleUserKey)
        d.removeObject(forKey: joinedKey)
        d.removeObject(forKey: playerIDKey)
    }
}

/// Settings card (only after seven taps on the version): the Players beta switch.
struct PlayersBetaCard: View {
    @AppStorage(PlayersBeta.onKey) private var on = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "person.3.fill").foregroundColor(Theme.gold)
                Text("Players beta").font(Theme.serif(18)).foregroundColor(Theme.gold)
            }
            Toggle(isOn: $on) {
                Text("Let people join the game (testing)")
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.cream)
            }
            .tint(Theme.gold)
            Text("Only for testing. When it's on, a \u{201C}Join the game\u{201D} card appears on the Scoreboard. Turn it off and the app is exactly as before. Tap the version seven times to hide this card again.")
                .font(Theme.book(.footnote))
                .foregroundColor(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}

/// Scoreboard card, shown only while the Players beta switch is on.
struct JoinGameLink: View {
    @AppStorage(PlayersBeta.onKey) private var on = false
    @AppStorage(PlayersBeta.nameKey) private var name = ""
    @State private var showJoin = false

    var body: some View {
        if on {
            Button { showJoin = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.title3)
                        .foregroundColor(Theme.gold)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name.isEmpty ? "Join the game (beta)" : "My game: " + name)
                            .font(Theme.serif(18))
                            .foregroundColor(Theme.gold)
                        Text(name.isEmpty ? "Sign in with Apple, pick a name, get C$10,000 play money." : "Your cash, holdings and orders. Tap to trade.")
                            .font(Theme.book(.footnote))
                            .foregroundColor(Theme.muted)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").foregroundColor(Theme.gold)
                }
                .card()
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $showJoin) { JoinGameSheet() }
        }
    }
}

/// The join screen: Sign in with Apple, then a player name.
struct JoinGameSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PlayersBeta.nameKey) private var savedName = ""
    @AppStorage(PlayersBeta.appleUserKey) private var appleUser = ""
    @State private var name = ""
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(savedName.isEmpty ? "Join the game" : "My game").font(Theme.serif(22)).foregroundColor(Theme.gold)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill").font(Theme.book(.title)).foregroundColor(Theme.gold)
                }
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .background(Theme.bgTop)
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        content
                        Text("Play money only. Nothing here is investment advice. Beta: test players may be reset.")
                            .font(Theme.book(.footnote))
                            .foregroundColor(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .readable()
                }
            }
        }
        .modifier(AppTextSize())
        .preferredColorScheme(Theme.colorScheme)
        .task { await checkAppleID() }
    }

    @ViewBuilder
    private var content: some View {
        if !savedName.isEmpty {
            BetaTradePage(name: savedName)
        } else if appleUser.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Play against the bots").font(Theme.serif(20)).foregroundColor(Theme.cream)
                Text("Get C$10,000 in play money and trade TSX stocks by the same rules as the bots. Sign in with Apple to keep your account safe.")
                    .font(Theme.book(.subheadline)).foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                SignInWithAppleButton(.signIn) { request in
                    request.requestedScopes = [.fullName]
                } onCompletion: { result in
                    switch result {
                    case .success(let auth):
                        if let cred = auth.credential as? ASAuthorizationAppleIDCredential {
                            appleUser = cred.user
                            if name.isEmpty, let given = cred.fullName?.givenName { name = given }
                            problem = nil
                        }
                    case .failure(let e):
                        if (e as? ASAuthorizationError)?.code != .canceled {
                            problem = "Sign in with Apple didn't finish. Try again."
                        }
                    }
                }
                .signInWithAppleButtonStyle(Theme.colorScheme == .light ? .black : .white)
                .frame(height: 46)
                if let problem { Text(problem).font(Theme.book(.footnote)).foregroundColor(Theme.amber) }
            }
            .card()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Pick your player name").font(Theme.serif(20)).foregroundColor(Theme.cream)
                Text("This is how you'll show on the leaderboard. 2 to 20 characters.")
                    .font(Theme.book(.footnote)).foregroundColor(Theme.muted)
                TextField("Player name", text: $name)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .font(Theme.book(.body))
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.inset))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.goldTrim, lineWidth: 1))
                Button {
                    Task { await join() }
                } label: {
                    Text(working ? "Joining…" : "Join with C$10,000")
                        .font(Theme.book(.body, .bold))
                        .foregroundColor(Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Capsule().fill(Theme.gold))
                }
                .buttonStyle(.plain)
                .disabled(working)
                if let problem { Text(problem).font(Theme.book(.footnote)).foregroundColor(Theme.amber).fixedSize(horizontal: false, vertical: true) }
            }
            .card()
        }
    }

    private func join() async {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let p = PlayersBeta.problem(with: clean) { problem = p; return }
        working = true
        defer { working = false }
        do {
            try await PlayersBeta.join(name: clean, appleUser: appleUser)
            problem = nil
        } catch PlayersBeta.JoinError.nameTaken {
            problem = "Someone already has that name. Try another."
        } catch let e as CKError where e.code == .notAuthenticated {
            problem = "Sign in to iCloud in the iPhone's Settings first. The game keeps your player in iCloud."
        } catch {
            problem = "Couldn't join just now (\(error.localizedDescription)). Check your connection and try again."
        }
    }

    /// If the Apple ID sign-in was revoked, start over.
    private func checkAppleID() async {
        guard !appleUser.isEmpty else { return }
        let state = try? await ASAuthorizationAppleIDProvider().credentialState(forUserID: appleUser)
        if state == .revoked || state == .notFound {
            PlayersBeta.signOut()
            appleUser = ""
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

    static let url = GameFeed.base + "data/open-test/game.json"

    init() {}
    init?(data: Data) {
        guard let g = GameData(data: data), let root = J.object(data) else { return nil }
        game = g
        for s in J.dicts(root["standings"]) {
            let id = J.text(s["Player id"]); if !id.isEmpty { idToName[id] = J.text(s["Player"]) }
        }
        filled = Set(J.dicts(root["trades"]).map { J.text($0["Order id"]) }.filter { !$0.isEmpty })
        rejected = J.dicts(root["rejected"]).map {
            Refused(id: J.text($0["Order id"]), player: J.text($0["Player"]), action: J.text($0["Action"]),
                    ticker: J.text($0["Ticker"]), reason: J.text($0["Reason"]), at: J.text($0["At (ET)"]),
                    shares: J.double($0["Shares"]))
        }
    }

    static func fetch() async -> OpenTestFile? {
        var req = URLRequest(url: URL(string: url)!)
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
    static func mine(playerID: String) async throws -> [BetaOrder] {
        let q = CKQuery(recordType: "Order", predicate: NSPredicate(format: "player == %@", playerID))
        q.sortDescriptors = [NSSortDescriptor(key: "placed", ascending: false)]
        let page = try await PlayersBeta.database.records(matching: q, resultsLimit: 100)
        return page.matchResults.compactMap { _, r in
            guard let rec = try? r.get() else { return nil }
            return BetaOrder(id: rec.recordID.recordName, action: rec["action"] as? String ?? "",
                             ticker: rec["ticker"] as? String ?? "", note: rec["note"] as? String ?? "",
                             shares: Int((rec["shares"] as? Int64) ?? 0), placed: rec["placed"] as? Date ?? Date())
        }
    }

    static func place(playerID: String, action: String, ticker: String, shares: Int, note: String) async throws {
        let id = CKRecord.ID(recordName: "order-" + UUID().uuidString)
        let rec = CKRecord(recordType: "Order", recordID: id)
        rec["player"] = playerID as CKRecordValue
        rec["game"] = "open" as CKRecordValue
        rec["action"] = action as CKRecordValue
        rec["ticker"] = ticker as CKRecordValue
        rec["shares"] = Int64(shares) as CKRecordValue
        rec["note"] = String(note.prefix(200)) as CKRecordValue
        rec["placed"] = Date() as CKRecordValue
        let result = try await PlayersBeta.database.modifyRecords(saving: [rec], deleting: [], savePolicy: .allKeys)
        if let r = result.saveResults[id], case .failure(let e) = r { throw e }
    }

    static func cancel(_ orderID: String) async throws {
        _ = try await PlayersBeta.database.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: orderID)])
    }

    static func quotes() async -> [QuoteRow] {
        guard let url = URL(string: GameFeed.base + "data/quotes.json"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let root = J.object(data) else { return [] }
        return J.dicts(root["Quotes"]).map {
            QuoteRow(ticker: J.text($0["Ticker"]), name: J.text($0["Name"]), time: J.text($0["Quote time (ET)"]),
                     last: J.double($0["Last (C$)"]), buy: J.double($0["Buy fill (C$)"]), sell: J.double($0["Sell fill (C$)"]))
        }.filter { !$0.ticker.isEmpty }
    }
}

/// The beta player's own page: cash, holdings, orders, and the order form.
struct BetaTradePage: View {
    let name: String
    @AppStorage(PlayersBeta.playerIDKey) private var playerID = ""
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

    private var displayName: String { file?.idToName[playerID] ?? name }
    private var standing: Standing? { file?.game.standings.first { $0.player == displayName } }
    private var positions: [Position] { file?.game.positions.filter { $0.player == displayName } ?? [] }
    private var cash: Double { standing?.cash ?? PlayersBeta.startingCash }
    private var pending: [BetaOrder] {
        let done = (file?.filled ?? []).union(Set(file?.rejected.map(\.id) ?? []))
        return orders.filter { !done.contains($0.id) }
    }
    private var myRefused: [OpenTestFile.Refused] {
        let mine = Set(orders.map(\.id))
        return (file?.rejected ?? []).filter { mine.contains($0.id) || $0.player == displayName }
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
            orderForm
            if !pending.isEmpty { pendingCard }
            if !myRefused.isEmpty { refusedCard }
            if !positions.isEmpty {
                HoldingsCard(player: displayName, positions: positions, cash: cash,
                             trades: file?.game.trades.filter { $0.player == displayName } ?? [])
            }
            Button("Leave the beta on this phone") { PlayersBeta.signOut() }
                .font(Theme.book(.footnote, .semibold))
                .foregroundColor(Theme.muted)
                .frame(minHeight: 44, alignment: .leading)
        }
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        if playerID.isEmpty, let id = try? await PlayersBeta.recordID() { playerID = id.recordName }
        async let f = OpenTestFile.fetch()
        async let q = BetaOrders.quotes()
        file = await f
        quotes = await q
        if !playerID.isEmpty {
            do { orders = try await BetaOrders.mine(playerID: playerID); problem = nil }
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
            smallLine("Orders fill at the referee's next 15-minute price (same rules as the bots: cash only, TSX shares and ETFs, 9:30 AM to 3:55 PM ET). Orders placed after hours wait for the next trading day.", Theme.muted)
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

    private func place() async {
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
        placing = true
        defer { placing = false }
        do {
            try await BetaOrders.place(playerID: playerID, action: action, ticker: t, shares: n, note: note)
            placed = action + " " + String(n) + " " + t + " sent. It fills at the next price run."
            sharesText = ""; note = ""
            orders = (try? await BetaOrders.mine(playerID: playerID)) ?? orders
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
                            try? await BetaOrders.cancel(o.id)
                            orders.removeAll { $0.id == o.id }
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

    private var refusedCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Not filled").font(Theme.serif(18)).foregroundColor(Theme.gold)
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
