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
                Text("From Tue Dec 15 a second game runs alongside the regular one. Each bot gets a separate $10,000 that can only hold the TSX 2x leveraged and inverse ETFs HOU/HOD (crude oil), CNDU/CNDD (TSX 60, formerly HXU/HXD) and SPXU/SPXD (S&P 500, formerly HSU/HSD), or cash. The same hours, cutoff and logging rules apply, and the scores are kept apart from the regular game. Use the Regular | Leveraged switch at the top of any page to see either game; alerts say which game they're about. Besides the TSX, the Leveraged game has a second benchmark: what $10,000 would be worth just holding CNDU (2x TSX 60) from the start.")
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
    }

    enum JoinError: Error { case nameTaken }

    static func signOut() {
        let d = UserDefaults.standard
        d.removeObject(forKey: nameKey)
        d.removeObject(forKey: appleUserKey)
        d.removeObject(forKey: joinedKey)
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
                        Text(name.isEmpty ? "Join the game (beta)" : "You're in: " + name)
                            .font(Theme.serif(18))
                            .foregroundColor(Theme.gold)
                        Text(name.isEmpty ? "Sign in with Apple, pick a name, get C$10,000 play money." : "C$10,000 play money. Trading opens in the next beta step.")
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
                Text("Join the game").font(Theme.serif(22)).foregroundColor(Theme.gold)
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
            VStack(alignment: .leading, spacing: 8) {
                Text("You're in as " + savedName).font(Theme.serif(20)).foregroundColor(Theme.cream)
                Text("Starting cash C$10,000.00 in play money.").font(Theme.book(.subheadline)).foregroundColor(Theme.text)
                Text("Trading and the leaderboard come in the next beta steps.").font(Theme.book(.footnote)).foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Leave the beta on this phone") { PlayersBeta.signOut() }
                    .font(Theme.book(.subheadline, .semibold))
                    .foregroundColor(Theme.gold)
                    .frame(minHeight: 44, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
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
