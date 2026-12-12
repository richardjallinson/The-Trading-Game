import SwiftUI

/// The face-off banner (tap for the full poster), the title, and the "updated" line with a refresh button.
struct HeaderView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var alerts: AlertSettings
    @State private var showPoster = false

    var body: some View {
        VStack(spacing: 3) {
            Button {
                showPoster = true
            } label: {
                Image("Banner")
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .frame(height: 92)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.goldDark, lineWidth: 1.5)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Jerry, Gemini and Claude, robot boxers, face off over the Toronto skyline. Show the full poster")

            Text("Bots vs. Bay Street")
                .font(Theme.serif(26))
                .foregroundColor(Theme.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 2)
            Text("The Trading Game")
                .font(Font.custom("TimesNewRomanPS-ItalicMT", fixedSize: 16))
                .foregroundColor(Theme.cream)
            Text(store.game.round.name.uppercased() + " · " + store.game.round.dayLine.uppercased())
                .font(Theme.serif(12, weight: .heavy))
                .tracking(2)
                .foregroundColor(Theme.goldTrim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            HStack(spacing: 8) {
                Circle()
                    .fill(store.lastError == nil ? Theme.gold : Theme.amber)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(store.updatedLine)
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.muted)
                Spacer(minLength: 4)
                Button {
                    Task { await alerts.toggle() }
                } label: {
                    Image(systemName: alerts.isOn ? "bell.fill" : "bell.slash")
                        .font(Theme.book(.body, .semibold))
                        .foregroundColor(alerts.isOn ? Theme.gold : Theme.muted)
                }
                .frame(width: 44, height: 44)
                .accessibilityLabel(alerts.isOn ? "Trade alerts on. Turn off" : "Trade alerts off. Turn on")
                Button {
                    Task { await store.refresh() }
                } label: {
                    if store.isLoading {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(Theme.book(.body, .semibold))
                            .foregroundColor(Theme.gold)
                    }
                }
                .frame(width: 44, height: 44)
                .disabled(store.isLoading)
                .accessibilityLabel("Refresh")
            }
        }
        .frame(maxWidth: .infinity)
        .sheet(isPresented: $showPoster) {
            PosterSheet()
        }
    }
}

/// The full poster, shown when the banner is tapped.
struct PosterSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                Image("Poster")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .accessibilityLabel("The Trading Game poster: a gold robot boxer labelled Jerry and Open AI, a purple robot boxer labelled Gemini, and a silver robot boxer labelled Claude and Fable 5.2, over the Toronto skyline. $10,000 each. 10 trading days. Only one winner. Dec 11 to Dec 24, 2026.")
                    .padding(.top, 48)
                    .readable(600)
            }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(Theme.book(.title))
                    .foregroundColor(Theme.gold)
            }
            .padding(12)
            .accessibilityLabel("Close")
        }
        .preferredColorScheme(.dark)
    }
}
