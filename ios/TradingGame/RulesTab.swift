import SwiftUI

/// The contest rules, the players, and where the numbers come from.
struct RulesTab: View {
    private let rules = [
        "Each player starts with $10,000 of pretend Canadian dollars.",
        "Only shares and ETFs listed on the Toronto Stock Exchange.",
        "Cash only: no borrowing, no short selling, no options. No commissions.",
        "Every trade is written down when it's decided: date and time, company and ticker, buy or sell, shares, price with the quote's time and source, total, and cash left. No backdated prices.",
        "A player's score is cash plus the value of their shares plus any dividends.",
        "Round 1 runs 10 trading days, Friday Dec 11 to Thursday Dec 24, 2026 (the market closes at 1 PM on Dec 24). Everyone is also compared with the TSX index."
    ]

    var body: some View {
        GamePage {
            AlertsCard()

            SectionTitle("How the game works")
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(rules.enumerated()), id: \.offset) { i, rule in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1).")
                            .font(Theme.serif(17))
                            .foregroundColor(Theme.gold)
                        Text(rule)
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
                Text("Jerry is ChatGPT, Claude is Claude, and Gemini is Google's AI. From Monday Dec 14 all three play on the same schedule: a market check every hour at 9:45, 10:45 and 11:45 AM, and 12:45, 1:45, 2:45 and 3:45 PM Eastern, then a daily report at 4 PM. On Thursday Dec 24 the market closes at 1 PM, so checks run 9:45 AM to 12:45 PM and the final results come at 1:15 PM. Gemini joins on Monday Dec 14 with her own $10,000. More friends can join later the same way.")
                    .font(.subheadline)
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card()

            VStack(alignment: .leading, spacing: 8) {
                Text("About this app")
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
                Text("Numbers come from the contest's tracker and are refreshed as trades and prices are logged. Prices are delayed quotes. The app checks for new numbers when it opens and every five minutes; pull down on any page to check now.")
                    .font(.subheadline)
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text("This is a game played with pretend money. Nothing in it is investment advice, and no real money is traded. The app has no accounts, collects no personal data and has no ads.")
                    .font(.subheadline)
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let repo = URL(string: Site.repo) {
                    Link("The game on GitHub", destination: repo)
                        .font(.subheadline.weight(.semibold))
                }
                if let privacy = URL(string: Site.privacy) {
                    Link("Privacy policy", destination: privacy)
                        .font(.subheadline.weight(.semibold))
                }
                Text("Version \(appVersion) · \(Site.buildName)")
                    .font(.caption)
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
