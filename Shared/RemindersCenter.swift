import Foundation
import UserNotifications

/// Hands the planned notifications to iOS.
extension Reminders {
    private static let category = "task"

    /// - Parameter asks: whether iOS may ask for permission now. It asks once, at the first reminder.
    /// - Returns: false when notifications are blocked in the settings of the iPhone.
    @discardableResult
    static func sync(_ data: AppData, asks: Bool, date: Date = .now) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let (today, now) = (Day(date), ClockTime(date))
        let notices = WaitingNotice.plan(data, today: today, now: now)
        let wanted = plan(data, today: today, now: now, limit: limit - notices.count)
        let wantedStamps = Dictionary(
            wanted.map { ($0.id, $0.stamp) } + notices.map { ($0.id, $0.stamp) }, uniquingKeysWith: { first, _ in first })

        var waiting: Set<String> = []
        var outdated: [String] = []
        for request in await center.pendingNotificationRequests() {
            if Renewal.isRenewal(request.identifier) { continue }
            // One that was put off by an hour is not in the plan, and stays as long as its task is open.
            if request.identifier.hasSuffix("|" + again), !isOver(request.identifier, data, today: today), data.remindersOff != true { continue }
            if let stamp = wantedStamps[request.identifier], stamp == request.content.userInfo["stamp"] as? String {
                waiting.insert(request.identifier)
            } else {
                outdated.append(request.identifier)
            }
        }
        center.removePendingNotificationRequests(withIdentifiers: outdated)

        let shown = await center.deliveredNotifications().map(\.request.identifier)
        center.removeDeliveredNotifications(withIdentifiers: shown.filter {
            WaitingNotice.isNotice($0) ? WaitingNotice.isOver($0, data, today: today) : isOver($0, data, today: today)
        })

        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined, asks, !wantedStamps.isEmpty {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
        }
        guard status != .denied else { return false }
        guard status != .notDetermined else { return true }

        for reminder in wanted where !waiting.contains(reminder.id) {
            try? await center.add(request(reminder))
        }
        for notice in notices where !waiting.contains(notice.id) {
            try? await center.add(request(notice))
        }
        return true
    }

    /// Call at launch, before a reminder can be answered.
    static func registerAnswers() {
        let actions = Answer.allCases.map { UNNotificationAction(identifier: $0.rawValue, title: $0.title) }
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: category, actions: actions, intentIdentifiers: []),
            Renewal.answers,
        ])
    }

    /// The same reminder once more in an hour. The task keeps its time.
    static func repeatLater(_ id: String, _ data: AppData) async {
        let parts = id.split(separator: "|")
        guard parts.count >= 2, let task = data.task(String(parts[0])) else { return }
        let content = UNMutableNotificationContent()
        content.title = task.title
        content.body = data.list(task.listID)?.name ?? ""
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = ["task": task.id]
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: "\(parts[0])|\(parts[1])|\(again)", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)))
    }

    /// Without buttons, since it speaks of many tasks. A tap opens the list of them.
    private static func request(_ notice: WaitingNotice) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        content.sound = .default
        content.userInfo = ["stamp": notice.stamp]
        return UNNotificationRequest(
            identifier: notice.id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: trigger(notice.day, notice.time), repeats: false))
    }

    private static func request(_ reminder: Reminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.list
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = ["task": reminder.taskID, "stamp": reminder.stamp]
        return UNNotificationRequest(
            identifier: reminder.id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: trigger(reminder), repeats: false))
    }
}
