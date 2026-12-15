import SwiftUI

/// The face-off banner (tap for the full poster), the title, and the "updated" line with a refresh button.
struct HeaderView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var alerts: AlertSettings
    @State private var showPoster = false

    /// Small note under the Updated line so people know when numbers change.
    private var scheduleLine: String {
        let lastScan = Fmt.todayET() == "2026-12-24" ? "12:45 PM" : "3:45 PM"
        return "Prices refresh every 15 min in market hours (quotes about 15 min delayed). Bots scan and trade at :45 each hour, 9:45 AM to " + lastScan + " ET."
    }

    var body: some View {
        VStack(spacing: 3) {
            Button {
                showPoster = true
            } label: {
                Image("Banner")
                    .resizable()
                    .aspectRatio(2.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.goldDark, lineWidth: 1.5)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Jerry, Gemini, Grok and Claude in business suits over the Toronto skyline, under the title Bots vs. Bay Street. Show the full poster")

            Text("Bots vs. Bay Street")
                .font(Theme.serif(26))
                .foregroundColor(Theme.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 2)
            Text("The Trading Game")
                .font(Theme.serifItalic(18))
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
                .frame(width: 44, height: 34)
                .accessibilityLabel(alerts.isOn ? "Trade alerts on. Turn off" : "Trade alerts off. Turn on")
                Button {
                    NotificationRouter.shared.showSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(Theme.book(.body, .semibold))
                        .foregroundColor(Theme.gold)
                }
                .frame(width: 44, height: 44)
                .accessibilityLabel("Settings")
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
                .frame(width: 44, height: 34)
                .disabled(store.isLoading)
                .accessibilityLabel("Refresh")
            }
            Text(scheduleLine)
                .font(Theme.book(.caption))
                .foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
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
                    .accessibilityLabel("Bots vs. Bay Street poster: Jerry, Gemini, Grok and Claude in suits in a Bay Street trading office, with the CN Tower at sunset behind them.")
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
        .preferredColorScheme(Theme.colorScheme)
    }
}
