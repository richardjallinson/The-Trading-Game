import SwiftUI
import UIKit

/// A picture of the standings, made for texting or posting (1080 x 1350, portrait).
struct ShareCardView: View {
    let game: GameData

    var body: some View {
        VStack(spacing: 14) {
            Color.clear
                .aspectRatio(900.0 / 298.0, contentMode: .fit)
                .overlay(Image(Art.banner(League.current)).resizable().scaledToFill())
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.goldDark, lineWidth: 1.5))
            Text(League.current.appTitle)
                .font(Theme.serif(30))
                .foregroundColor(Theme.gold)
            Text(game.round.name.uppercased() + " · " + game.round.dayLine.uppercased())
                .font(Theme.serif(12, weight: .heavy))
                .tracking(2)
                .foregroundColor(Theme.goldTrim)

            VStack(spacing: 8) {
                ForEach(game.standings.prefix(6)) { s in
                    HStack(spacing: 8) {
                        Text("#\(s.rank)")
                            .font(Theme.serif(17))
                            .foregroundColor(Theme.goldTrim)
                            .frame(width: 30, alignment: .leading)
                        PlayerDot(name: s.player, size: 10)
                        Text(s.player)
                            .font(Theme.serif(17, weight: .semibold))
                            .foregroundColor(Theme.cream)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(Fmt.money(s.totalValue))
                                .font(Theme.serif(16, weight: .bold))
                                .foregroundColor(Theme.text)
                            Text(Fmt.pct(s.returnPct))
                                .font(Theme.serif(13, weight: .bold))
                                .foregroundColor(PlayerStyle.tone(s.returnPct))
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.panelTop))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(s.rank == 1 ? Theme.gold : Theme.goldDark, lineWidth: s.rank == 1 ? 2 : 1))
                }
                if let b = game.benchmark {
                    HStack {
                        PlayerDot(name: League.current.indexShort, isBenchmark: true, size: 10)
                        Text(League.current.indexShort + " index").foregroundColor(Theme.muted)
                        Spacer()
                        Text(Fmt.pct(b.returnPct)).bold().foregroundColor(PlayerStyle.tone(b.returnPct))
                    }
                    .font(Theme.serif(15, weight: .regular))
                    .padding(.horizontal, 12)
                }
            }

            Spacer(minLength: 0)
            Text((game.updated.isEmpty ? "" : "As of " + Fmt.when(game.updated) + " ET · ") + (League.current.isUS ? "US$10,000" : "$10,000") + " of pretend money each")
                .font(Theme.serif(12, weight: .regular))
                .foregroundColor(Theme.muted)
        }
        .padding(22)
        .frame(width: 360, height: 450)
        .background(LinearGradient(colors: [Theme.bgTop, Theme.bg], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
    }
}

/// The "Share the standings" button: draws the card and opens the share sheet.
struct ShareStandingsButton: View {
    let game: GameData
    @State private var image: UIImage?

    var body: some View {
        Button {
            let renderer = ImageRenderer(content: ShareCardView(game: game))
            renderer.scale = 3
            image = renderer.uiImage
        } label: {
            Label("Share the standings", systemImage: "square.and.arrow.up")
                .font(Theme.book(.subheadline, .semibold))
                .foregroundColor(Theme.ink)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(Theme.goldTrim))
        }
        .buttonStyle(.plain)
        .disabled(game.standings.isEmpty)
        .sheet(isPresented: Binding(get: { image != nil }, set: { if !$0 { image = nil } })) {
            if let image {
                ActivitySheet(items: [image, "Who's winning " + League.current.appTitle + "? " + Site.web])
                    .presentationDetents([.medium, .large])
            }
        }
    }
}

/// The iOS share sheet.
struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
