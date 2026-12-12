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
                LessonRow(lesson: l)
            }
        }
        .card()
    }
}

/// One lesson in three short parts. Long parts are cut to two lines with "Read more".
struct LessonRow: View {
    let lesson: Lesson
    @State private var expanded = false

    private var parts: [(String, String)] {
        [("What happened", lesson.evidence), ("What it learned", lesson.lesson), ("Next time", lesson.action)]
            .filter { !$0.1.isEmpty }
    }
    private var isLong: Bool { parts.contains { $0.1.count > 90 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(parts, id: \.0) { label, text in
                VStack(alignment: .leading, spacing: 1) {
                    Text(label.uppercased())
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundColor(Theme.goldTrim)
                    Text(text)
                        .font(Theme.book(.subheadline))
                        .foregroundColor(label == "What it learned" ? Theme.cream : Theme.text)
                        .lineLimit(expanded ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if isLong {
                Button(expanded ? "Show less" : "Read more") {
                    withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                }
                .font(Theme.book(.footnote, .semibold))
                .foregroundColor(Theme.gold)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.inset.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
