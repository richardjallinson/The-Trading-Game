import SwiftUI

/// What each player learned, newest first, from the 4 PM reports.
struct LessonsTab: View {
    @EnvironmentObject var store: DataStore

    var body: some View {
        GamePage {
            SectionTitle("What they learned")
            Note("After each day's 4 PM report, each player writes down what it learned and what it will do differently.")
            ForEach(store.game.standings) { s in
                LessonsCard(player: s.player, lessons: lessons(for: s.player))
            }
        }
    }

    private func lessons(for player: String) -> [Lesson] {
        store.game.lessons.filter { $0.player == player }
            .sorted { a, b in a.time == b.time ? a.id < b.id : a.time > b.time }
    }
}

struct LessonsCard: View {
    let player: String
    let lessons: [Lesson]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                PlayerDot(name: player)
                Text(player)
                    .font(Theme.serif(20))
                    .foregroundColor(Theme.gold)
            }
            if lessons.isEmpty {
                Text("No lessons yet. They appear after the 4 PM report.")
                    .font(Theme.book(.subheadline))
                    .foregroundColor(Theme.muted)
            }
            ForEach(Array(lessons.enumerated()), id: \.element.id) { i, l in
                if i == 0 || String(lessons[i - 1].time.prefix(10)) != String(l.time.prefix(10)) {
                    Text(Fmt.when(String(l.time.prefix(10)), dateOnly: true).uppercased())
                        .font(Theme.serif(12, weight: .heavy))
                        .tracking(1.5)
                        .foregroundColor(Theme.goldTrim)
                        .padding(.top, 4)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(l.lesson)
                        .font(Theme.serif(15))
                        .foregroundColor(Theme.cream)
                        .fixedSize(horizontal: false, vertical: true)
                    if !l.evidence.isEmpty {
                        (Text("What happened: ").bold().foregroundColor(Theme.goldTrim) + Text(l.evidence).foregroundColor(Theme.text))
                            .font(Theme.book(.footnote))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !l.action.isEmpty {
                        (Text("Next time: ").bold().foregroundColor(Theme.goldTrim) + Text(l.action).foregroundColor(Theme.text))
                            .font(Theme.book(.footnote))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .card()
    }
}
