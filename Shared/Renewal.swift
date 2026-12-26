import Foundation
import UserNotifications

/// With a free Apple account the app opens for 7 days after each signing.
/// AltStore can renew it without changing the app itself, so the app cannot see a renewal: it has to be told.
enum Renewal {
    static let days = 7
    /// The name that the person gives the shortcut on the phone.
    static let shortcut = "חידוש המשימות"
    static let time = ClockTime(hour: 19, minute: 0)!
    /// The answer under the notification.
    static let doneAnswer = "renewed"

    private static let category = "renewal"
    /// Without the "|" of the task reminders, so the two are never mixed up.
    private static let prefix = "renewal-"

    static func isRenewal(_ id: String) -> Bool { id.hasPrefix(prefix) }

    // MARK: Days

    /// The last day, or nil when the app was not signed for a limited time.
    static func end(signedUntil: Day?, renewedOn: Day?) -> Day? {
        guard let signedUntil else { return nil }
        return max(signedUntil, renewedOn.map { $0 + days } ?? signedUntil)
    }

    /// One evening each, from three days before the end.
    static func reminderDays(end: Day, today: Day, now: ClockTime) -> [Day] {
        [3, 2, 1].map { end - $0 }.filter { ($0, time) > (today, now) }
    }

    /// The day that is written in the signature of the installed app.
    static func signedUntil(_ profile: Data) -> Day? {
        guard let start = profile.range(of: Data("<plist".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.upperBound..<profile.endIndex),
              let content = try? PropertyListSerialization.propertyList(
                  from: profile.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let date = content["ExpirationDate"] as? Date
        else { return nil }
        return Day(date)
    }

    static func installedUntil() -> Day? {
        guard let file = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let profile = try? Data(contentsOf: file) else { return nil }
        return signedUntil(profile)
    }

    // MARK: The circle on the Lock Screen

    private static var shared: UserDefaults? { AppGroup.granted().flatMap { UserDefaults(suiteName: $0.identifier) } }
    private static let endKey = "renewalEnd"

    /// The widget cannot read what the app keeps for itself, so the app writes the last day for it.
    static func share(end: Day?) {
        shared?.set(end?.iso, forKey: endKey)
    }

    /// The last day as the widget knows it. The widget is signed together with the app,
    /// so it knows about a new installation even before the app was opened.
    static func sharedEnd() -> Day? {
        [shared?.string(forKey: endKey).flatMap(Day.init(iso:)), installedUntil()].compactMap(\.self).max()
    }

    /// The days to prepare for the circle, up to the first one after the end.
    /// Prepared ahead, because iOS may stop asking the widget once the signature is over.
    static func countdown(end: Day?, today: Day) -> [Day] {
        guard let end else { return [today] }
        let last = min(max(end.number + 1 - today.number, 0), days + 1)
        return (0...last).map { today + $0 }
    }

    /// How much of the ring is full.
    static func part(end: Day, today: Day) -> Double {
        min(max(Double(end.number - today.number) / Double(days), 0), 1)
    }

    static func text(end: Day, today: Day) -> String {
        switch end.number - today.number {
        case ..<0: "לא נרשם חידוש"
        case 0: "נגמר היום"
        case 1: "נשאר יום אחד"
        case let left: "נשארו \(left) ימים"
        }
    }

    // MARK: Links

    static let link = URL(string: "\(TaskLink.scheme)://\(doneAnswer)")

    static func isDone(_ url: URL) -> Bool { url.scheme == TaskLink.scheme && url.host() == doneAnswer }

    /// Opens the settings and records nothing.
    static let show = URL(string: "\(TaskLink.scheme)://renewal")

    static func isShow(_ url: URL) -> Bool { url.scheme == TaskLink.scheme && url.host() == "renewal" }

    /// Runs the shortcut, which comes back to the app when it worked.
    static var run: URL? {
        var parts = URLComponents()
        parts.scheme = "shortcuts"
        parts.host = "x-callback-url"
        parts.path = "/run-shortcut"
        parts.queryItems = [
            URLQueryItem(name: "name", value: shortcut),
            URLQueryItem(name: "x-success", value: link?.absoluteString),
        ]
        return parts.url
    }

    // MARK: Notifications

    static var answers: UNNotificationCategory {
        UNNotificationCategory(
            identifier: category, actions: [UNNotificationAction(identifier: doneAnswer, title: "כבר חידשתי")],
            intentIdentifiers: [])
    }

    static func sync(end: Day?, date: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let wanted = end.map { reminderDays(end: $0, today: Day(date), now: ClockTime(date)) } ?? []
        let ids = Set(wanted.map { prefix + $0.iso })

        let waiting = Set(await center.pendingNotificationRequests().map(\.identifier).filter(isRenewal))
        center.removePendingNotificationRequests(withIdentifiers: Array(waiting.subtracting(ids)))

        // One on the screen from before a renewal is not true any more.
        let current = Set(end.map { end in [3, 2, 1].map { prefix + (end - $0).iso } } ?? [])
        let shown = Set(await center.deliveredNotifications().map(\.request.identifier).filter(isRenewal))
        center.removeDeliveredNotifications(withIdentifiers: Array(shown.subtracting(current)))

        guard let end, await center.notificationSettings().authorizationStatus == .authorized else { return }
        for day in wanted where !waiting.contains(prefix + day.iso) {
            let content = UNMutableNotificationContent()
            content.title = "חידוש האפליקציה: \(text(end: end, today: day))"
            content.body = "בבית, כשהמחשב דלוק והטלפון באותו Wi-Fi: הגדרות, \"חידוש עכשיו\"."
            content.sound = .default
            content.categoryIdentifier = category
            let when = Reminders.trigger(Reminder(taskID: "", title: "", list: "", day: day, time: time))
            try? await center.add(UNNotificationRequest(
                identifier: prefix + day.iso, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}
