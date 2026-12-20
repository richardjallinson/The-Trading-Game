import Foundation
import SwiftUI
import UserNotifications
import BackgroundTasks
import WidgetKit
import UIKit
import CloudKit

/// Trade alerts without a server.
///
/// iOS wakes the app in the background from time to time (usually every 15 minutes to a few
/// hours, depending on how often the person opens it). Each time, the app downloads
/// data/game.json, compares it with what it saw last, and posts a local notification for any
/// new trade or a change of leader. Nothing about the person leaves the phone.
enum Alerts {
    static let refreshTaskID = "com.richardallinson.botsvsbaystreet.refresh"

    private static let defaults = UserDefaults.standard
    private static let enabledKey = "alertsEnabled"
    private static let tradeCountsKey = "seenTradeCounts"
    private static let leaderKey = "seenLeader"

    static var isEnabled: Bool {
        get { defaults.bool(forKey: enabledKey) }
        set { defaults.set(newValue, forKey: enabledKey) }
    }

    /// The separate "two or more bots own the same stock" switch. On unless turned off.
    private static let crowdKey = "crowdAlertsEnabled"
    private static let seenCrowdKey = "seenCrowd"
    static var crowdEnabled: Bool {
        get { defaults.object(forKey: crowdKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: crowdKey) }
    }

    struct Message {
        let id: String
        let title: String
        let body: String
        let tab: String
    }

    /// Compares the numbers with the last ones seen and remembers the new state.
    /// The first time it runs it only remembers, so nobody gets alerts for old trades.
    static func news(in game: GameData) -> [Message] {
        var counts: [String: Int] = [:]
        for t in game.trades { counts[t.player, default: 0] += 1 }
        let oldCounts = defaults.dictionary(forKey: tradeCountsKey) as? [String: Int]
        defaults.set(counts, forKey: tradeCountsKey)

        let leader = soleLeader(game)
        let oldLeader = defaults.string(forKey: leaderKey)
        if let leader { defaults.set(leader.player, forKey: leaderKey) }

        let crowd = crowdNow(game)
        let oldCrowd = defaults.stringArray(forKey: seenCrowdKey)
        defaults.set(Array(crowd.keys), forKey: seenCrowdKey)

        guard let oldCounts else { return [] }

        // A player's newest trades are the ones past the count seen last time.
        // Counting per player means a corrected price or time never looks like a new trade.
        var fresh: [Trade] = []
        for (player, n) in counts {
            let before = oldCounts[player] ?? 0
            guard n > before else { continue }
            let theirs = game.trades.filter { $0.player == player }
                .sorted { $0.decisionTime == $1.decisionTime ? $0.id < $1.id : $0.decisionTime < $1.decisionTime }
            fresh += theirs.suffix(n - before)
        }

        var out: [Message] = []
        if fresh.count > 3 {
            let who = Array(Set(fresh.map { $0.player.shortPlayerName })).sorted().joined(separator: ", ")
            out.append(Message(id: "trades-\(game.updated)", title: "\(fresh.count) new trades",
                               body: who + " made moves. Tap to see the trade log.", tab: "trades"))
        } else {
            for t in fresh { out.append(message(for: t)) }
        }

        if let leader, let oldLeader, leader.player != oldLeader {
            out.append(Message(
                id: "leader-\(leader.player)-\(game.updated)",
                title: leader.player.shortPlayerName + " takes the lead",
                body: leader.player + " is now first with " + Fmt.money(leader.totalValue)
                    + " (" + Fmt.pct(leader.returnPct) + "), passing " + oldLeader.shortPlayerName + ".",
                tab: "scoreboard"))
        }
        if let oldCrowd {
            for (ticker, holders) in crowd.sorted(by: { $0.key < $1.key }) where !oldCrowd.contains(ticker) {
                let names = holders.map(\.shortPlayerName)
                out.append(Message(id: "crowd-\(ticker)-\(game.updated)",
                                   title: "Crowd favourite: " + ticker,
                                   body: names.joined(separator: ", ") + " now all own " + ticker + ".",
                                   tab: "radar"))
            }
        }
        return out
    }

    /// Tickers that two or more players own right now, with who owns them.
    private static func crowdNow(_ game: GameData) -> [String: [String]] {
        if !game.radar.crowd.isEmpty {
            var out: [String: [String]] = [:]
            for c in game.radar.crowd { out[c.ticker] = c.holders }
            return out
        }
        var holders: [String: [String]] = [:]
        for p in game.positions where (p.shares ?? 0) > 0 && !p.ticker.isEmpty {
            if !(holders[p.ticker]?.contains(p.player) ?? false) { holders[p.ticker, default: []].append(p.player) }
        }
        return holders.filter { $0.value.count > 1 }
    }

    private static func soleLeader(_ game: GameData) -> Standing? {
        let rows = game.standings
        guard let top = rows.first, rows.count > 1, top.totalValue != nil, top.totalValue != rows[1].totalValue else { return nil }
        return top
    }

    private static func message(for t: Trade) -> Message {
        let verb = t.action.lowercased().hasPrefix("s") ? "sold" : "bought"
        var body = Fmt.shares(t.shares) + " " + (t.ticker.isEmpty ? t.company : t.ticker)
        if let p = t.price { body += " at " + Fmt.money(p) }
        if let total = t.total { body += " (" + Fmt.money(total) + ")" }
        body += "."
        if !t.notes.isEmpty { body += " Why: " + t.notes }
        let what = t.ticker.isEmpty ? t.company : t.ticker
        return Message(id: "trade-\(t.player)-\(t.decisionTime)-\(t.id)",
                       title: t.player.shortPlayerName + " " + verb + " " + what,
                       body: body, tab: "trades")
    }

    // MARK: Notifications

    /// Asks iOS for permission. Returns true if alerts can be shown.
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        return granted
    }

    static func permissionDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    static func post(_ messages: [Message]) async {
        guard isEnabled, !messages.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        for m in messages where m.tab != "radar" || crowdEnabled {
            let content = UNMutableNotificationContent()
            content.title = m.title
            content.body = m.body
            content.sound = .default
            content.threadIdentifier = "bots-vs-bay-street"
            content.userInfo = ["tab": m.tab]
            try? await center.add(UNNotificationRequest(identifier: m.id, content: content, trigger: nil))
        }
    }

    // MARK: Background checks

    /// Asks iOS to wake the app for a check in about 15 minutes. iOS decides the real time.
    static func scheduleBackgroundCheck() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// The work done when iOS wakes the app.
    static func backgroundCheck() async {
        scheduleBackgroundCheck()
        guard case .success(let game) = await GameFeed.fetch() else { return }
        let messages = news(in: game)
        // With instant alerts on, the same news already arrived as a push, so don't repeat it.
        if !InstantAlerts.isActive { await post(messages) }
        reloadWidgets()
    }

    static func reloadWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Opens the right tab when a notification is tapped, and shows alerts even if the app is open.
final class NotificationRouter: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()

    @Published var requestedTab: String?
    /// Set when a tapped alert belongs to a game: "[Leveraged] …" alerts open the Leveraged game.
    @Published var requestedLeague: League?
    /// Settings opens as a sheet from the gold cog in the header.
    @Published var showSettings = false
    /// Opens the News page, Oil | Markets (header newspaper button or the Scoreboard link).
    @Published var showOilNews = false
    /// Opens a Trash Talk room ("bay" or "wall") when an @mention notification is tapped.
    @Published var chatRoom: String?

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        // Local alerts carry "tab"; instant (CloudKit) alerts open the trade log.
        var tab = info["tab"] as? String ?? "trades"
        if let ck = CKNotification(fromRemoteNotificationDictionary: info) as? CKQueryNotification,
           let t = ck.recordFields?["tab"] as? String, !t.isEmpty {
            tab = t
        }
        // Leveraged alerts' titles start with "[Leveraged] "; every other alert is the regular game's.
        if let ck = CKNotification(fromRemoteNotificationDictionary: info) as? CKQueryNotification,
           let room = ck.recordFields?["room"] as? String, !room.isEmpty {
            DispatchQueue.main.async { self.chatRoom = room }
            completionHandler()
            return
        }
        let title = response.notification.request.content.title
        let league: League = title.hasPrefix("[Leveraged]") ? .leveraged
            : (title.hasPrefix("[Wall Street]") ? .wall : .regular)
        DispatchQueue.main.async {
            self.requestedLeague = league
            self.requestedTab = tab
        }
        completionHandler()
    }
}

/// The on/off switch shown in the header and on the Rules tab.
@MainActor
final class AlertSettings: ObservableObject {
    @Published var isOn: Bool = Alerts.isEnabled
    @Published var blockedInSettings = false
    @Published var instant: Bool = InstantAlerts.isActive
    @Published var crowdOn: Bool = Alerts.crowdEnabled

    func setCrowd(_ on: Bool) async {
        Alerts.crowdEnabled = on
        crowdOn = on
        if isOn { await InstantAlerts.updateCrowd() }
    }

    func toggle() async {
        if isOn {
            set(false)
            await InstantAlerts.unsubscribe()
            instant = false
            return
        }
        if await Alerts.requestPermission() {
            blockedInSettings = false
            set(true)
            Alerts.scheduleBackgroundCheck()
            instant = await InstantAlerts.subscribe()
        } else {
            blockedInSettings = await Alerts.permissionDenied()
            set(false)
        }
    }

    private func set(_ on: Bool) {
        Alerts.isEnabled = on
        isOn = on
    }

    /// Notices if the person turned notifications off in the Settings app.
    func recheck() async {
        if isOn, await Alerts.permissionDenied() {
            blockedInSettings = true
            set(false)
            return
        }
        // Instant alerts may become available later (signed in to iCloud, or the push setup finished).
        // Check every time the app comes to the front that the iCloud subscription is really there.
        if isOn { instant = await InstantAlerts.ensure() }
    }
}

/// Explains trade alerts and turns them on or off.
struct AlertsCard: View {
    @EnvironmentObject var alerts: AlertSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: alerts.isOn ? "bell.fill" : "bell")
                    .foregroundColor(Theme.gold)
                Text("Trade alerts")
                    .font(Theme.serif(18))
                    .foregroundColor(Theme.gold)
                Spacer()
                Toggle("Trade alerts", isOn: Binding(
                    get: { alerts.isOn },
                    set: { _ in Task { await alerts.toggle() } }
                ))
                .labelsHidden()
                .tint(Theme.goldTrim)
            }
            Text(alerts.isOn && alerts.instant
                 ? "Instant alerts are on: you'll get a notification within seconds when a bot buys or sells, or when the lead changes."
                 : "Get a notification when a bot buys or sells, or when the lead changes. Alerts arrive within seconds when instant alerts are available; otherwise your iPhone checks in the background, which can take a few minutes to an hour.")
                .font(Theme.book(.subheadline))
                .foregroundColor(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Divider().background(Theme.line)
            HStack {
                Image(systemName: "person.3.fill").foregroundColor(Theme.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Crowd favourite alerts")
                        .font(Theme.book(.subheadline, .semibold))
                        .foregroundColor(Theme.cream)
                    Text("When two or more bots end up owning the same stock.")
                        .font(Theme.book(.footnote))
                        .foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle("Crowd favourite alerts", isOn: Binding(
                    get: { alerts.crowdOn },
                    set: { v in Task { await alerts.setCrowd(v) } }
                ))
                .labelsHidden()
                .tint(Theme.goldTrim)
                .disabled(!alerts.isOn)
            }
            .opacity(alerts.isOn ? 1 : 0.55)
            if alerts.blockedInSettings {
                Text("Notifications are turned off for this app. Turn them on in Settings, then try again.")
                    .font(Theme.book(.footnote))
                    .foregroundColor(Theme.amber)
                    .fixedSize(horizontal: false, vertical: true)
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Open Settings", destination: url)
                        .font(Theme.book(.subheadline, .semibold))
                }
            }
        }
        .card()
    }
}

/// Instant trade alerts through Apple's CloudKit, with no server of our own.
///
/// The app subscribes to new "Alert" records in the app's public CloudKit database.
/// When data/game.json changes on GitHub, a GitHub Action writes one "Alert" record per trade
/// or lead change, and CloudKit pushes it to every subscribed iPhone within seconds.
/// If the subscription can't be made (no iCloud account, or the setup isn't finished),
/// the background checks above keep working as before.
enum InstantAlerts {
    static let containerID = "iCloud.com.richardallinson.botsvsbaystreet"
    static let subscriptionID = "trade-alerts"
    private static let activeKey = "instantAlertsActive"

    static var isActive: Bool {
        get { UserDefaults.standard.bool(forKey: activeKey) }
        set { UserDefaults.standard.set(newValue, forKey: activeKey) }
    }

    private static var database: CKDatabase { CKContainer(identifier: containerID).publicCloudDatabase }

    /// Trade and lead alerts (tab "trades") and crowd-favourite alerts (tab "radar") have their own
    /// subscriptions, so the crowd switch works on its own. If CloudKit can't filter on "tab" yet
    /// (the field needs a Queryable index), one catch-all subscription is used as before.
    static let crowdSubscriptionID = "crowd-alerts"
    static let filteredTradesID = "trade-alerts-trades"
    private static let filteredKey = "instantAlertsFiltered"

    private static func makeSubscription(id: String, predicate: NSPredicate) -> CKQuerySubscription {
        let sub = CKQuerySubscription(recordType: "Alert", predicate: predicate,
                                      subscriptionID: id, options: [.firesOnRecordCreation])
        let info = CKSubscription.NotificationInfo()
        // The record's own "title" and "body" become the alert's text.
        info.titleLocalizationKey = "%1$@"
        info.titleLocalizationArgs = ["title"]
        info.alertLocalizationKey = "%1$@"
        info.alertLocalizationArgs = ["body"]
        info.desiredKeys = ["tab"]
        info.soundName = "default"
        sub.notificationInfo = info
        return sub
    }

    @MainActor
    static func subscribe() async -> Bool {
        UIApplication.shared.registerForRemoteNotifications()
        do {
            _ = try await database.save(makeSubscription(id: filteredTradesID, predicate: NSPredicate(format: "tab == %@", "trades")))
            _ = try? await database.deleteSubscription(withID: subscriptionID)
            UserDefaults.standard.set(true, forKey: filteredKey)
            isActive = true
        } catch {
            // Filtering isn't available yet: one subscription for every alert, as before.
            UserDefaults.standard.set(false, forKey: filteredKey)
            do {
                _ = try await database.save(makeSubscription(id: subscriptionID, predicate: NSPredicate(value: true)))
                isActive = true
            } catch {
                isActive = false
            }
        }
        if isActive { await updateCrowd() }
        return isActive
    }

    /// Adds or removes the crowd-favourite subscription to match the switch.
    static func updateCrowd() async {
        guard UserDefaults.standard.bool(forKey: filteredKey) else { return }
        if Alerts.crowdEnabled {
            _ = try? await database.save(makeSubscription(id: crowdSubscriptionID, predicate: NSPredicate(format: "tab == %@", "radar")))
        } else {
            _ = try? await database.deleteSubscription(withID: crowdSubscriptionID)
        }
    }

    /// Makes sure this iPhone's subscription really exists in CloudKit (for example after moving
    /// from an Xcode install to TestFlight, which use different CloudKit environments but keep
    /// the app's settings). Re-subscribes if it's missing. Returns whether instant alerts are on.
    @MainActor
    static func ensure() async -> Bool {
        UIApplication.shared.registerForRemoteNotifications()
        let ids = [filteredTradesID, subscriptionID]
        do {
            let found: [CKSubscription.ID: Result<CKSubscription, Error>] = try await database.subscriptions(for: ids)
            let exists = found.values.contains { result in
                if case .success = result { return true }
                return false
            }
            if exists {
                isActive = true
                await updateCrowd()
                return true
            }
        } catch {
            // Couldn't check (offline or not signed in): try to subscribe again below.
        }
        isActive = false
        return await subscribe()
    }

    static func unsubscribe() async {
        guard isActive else { return }
        for id in [subscriptionID, filteredTradesID, crowdSubscriptionID] {
            _ = try? await database.deleteSubscription(withID: id)
        }
        isActive = false
    }
}
