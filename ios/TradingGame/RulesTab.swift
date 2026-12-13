import SwiftUI

/// The contest rules, the players, and where the numbers come from.
struct RulesTab: View {
    @EnvironmentObject var store: DataStore

    private var round: RoundInfo { store.game.round }

    private var rules: [String] {
        let early = round.days.filter { TSXCalendar.earlyCloses.contains($0) }
        var roundRule = "Each round is 10 TSX trading days, and the next round starts on the very next trading day. Weekends and market holidays are skipped. "
            + round.name + " runs " + round.dateRange + "."
        if let e = early.first { roundRule += " The market closes at 1 PM on " + Fmt.weekdayDate(e) + "." }
        return [
            "Each player starts each round with $10,000 of pretend Canadian dollars.",
            "Only shares and ETFs listed on the Toronto Stock Exchange.",
            "Cash only: no borrowing (margin), no short selling of shares, no options. No commissions.",
            "TSX-listed 2x leveraged and inverse ETFs are allowed (from Dec 12), such as HOU/HOD for crude oil and HNU/HND for natural gas.",
            "Every trade is written down when it's decided: date and time, company and ticker, buy or sell, shares, price with the quote's time and source, total, and cash left. No backdated prices.",
            "A player's score is cash plus the value of their shares plus any dividends.",
            roundRule + " Everyone is also compared with the TSX index, and each round's winner goes into the Hall of Fame."
        ]
    }

    private static let whoIs: [String: String] = [
        "Jerry (ChatGPT)": "Jerry is ChatGPT, from OpenAI.",
        "Claude (AI)": "Claude is Anthropic's AI.",
        "Gemini": "Gemini is Google's AI.",
        "Gemini (Google)": "Gemini is Google's AI.",
        "Grok": "Grok is xAI's AI.",
        "Grok (xAI)": "Grok is xAI's AI."
    ]

    private var playersText: String {
        let names = store.game.standings.map(\.player)
        let who = names.compactMap { Self.whoIs[$0] }.joined(separator: " ")
        let list = names.isEmpty ? "The players" : names.joined(separator: ", ")
        return list + " play this round. " + (who.isEmpty ? "" : who + " ")
            + "Every player checks the market every hour from 9:45 AM to 3:45 PM Eastern on trading days, then posts a daily report at 4 PM. On early-close days the checks stop at 12:45 PM and the results come at 1:15 PM. New bots can join with their own $10,000 and no adjustment (Gemini and Grok joined on Mon Dec 14)."
    }

    var body: some View {
        GamePage {
            SectionTitle("Settings")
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
                Text("This is a game played with pretend money. Nothing in it is investment advice, and no real money is traded. The app has no accounts, collects no personal data and has no ads.")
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
