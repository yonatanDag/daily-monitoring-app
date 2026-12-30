import Foundation
import UserNotifications

/// One notification for one date of one task.
struct Reminder: Equatable, Sendable {
    let taskID: String
    let title: String
    let list: String
    let day: Day
    let time: ClockTime

    var id: String { "\(taskID)|\(day.iso)" }
    /// Changes when anything that the notification shows, or its time, changes.
    var stamp: String { [time.text, title, list].joined(separator: "|") }
}

/// Decides which notifications wait on the phone, and hands them to iOS.
/// The app and the widget both call `sync` after a change, so a task ticked in the widget does not notify.
enum Reminders {
    /// The buttons under a reminder.
    enum Answer: String, CaseIterable, Sendable {
        case done, later, tomorrow

        var title: String {
            switch self {
            case .done: "בוצע"
            case .later: "עוד שעה"
            case .tomorrow: "מחר"
            }
        }
    }

    private static let category = "task"
    /// The end of the name of a reminder that comes again after an hour.
    private static let again = "again"

    /// iOS keeps only 64 waiting notifications of an app.
    static let limit = 60

    /// - Parameter limit: how many places are left for them.
    static func plan(_ data: AppData, today: Day, now: ClockTime, limit: Int = Reminders.limit) -> [Reminder] {
        guard data.remindersOff != true else { return [] }
        let all = data.tasks.flatMap { task -> [Reminder] in
            // A task that waits for an answer is quiet, and WaitingNotice speaks of it.
            guard !task.isDone, task.waiting == nil, let time = task.time ?? data.regularTime else { return [] }
            return dates(of: task, today: today)
                .filter { ($0, time) > (today, now) }
                .map { Reminder(taskID: task.id, title: task.title, list: data.list(task.listID)?.name ?? "", day: $0, time: time) }
        }
        return Array(all.sorted { ($0.day, $0.time, $0.id) < ($1.day, $1.time, $1.id) }.prefix(limit))
    }

    /// A repeating task gets its following dates too, so it notifies also when an earlier date was not ticked.
    private static func dates(of task: TaskItem, today: Day) -> [Day] {
        guard let day = task.schedule.day else { return [] }
        guard let rule = task.repeats else { return [day] }
        var dates = [day]
        var next = task.repeatsFrom ?? day
        while dates.count < (rule == .daily ? 14 : 5) {
            next = next + rule.days
            if next > day, next >= today { dates.append(next) }
        }
        return dates
    }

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

    /// The day that a reminder speaks of.
    static func day(_ id: String) -> Day? {
        let parts = id.split(separator: "|")
        return parts.count >= 2 ? Day(iso: String(parts[1])) : nil
    }

    /// True when a notification on the screen speaks of a task that is done, deleted, moved to a later day or waits for an answer.
    /// The one of yesterday stays while its day can be ticked.
    static func isOver(_ id: String, _ data: AppData, today: Day = Day(.now)) -> Bool {
        let parts = id.split(separator: "|")
        guard parts.count >= 2, let day = Day(iso: String(parts[1])) else { return false }
        guard let task = data.task(String(parts[0])), !task.isDone, task.waiting == nil, let planned = task.schedule.day else { return true }
        return planned > day && !(day >= today - 1 && task.missedDays(on: today).contains(day))
    }

    static func taskID(_ id: String) -> String? {
        id.split(separator: "|").first.map(String.init)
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

    static func trigger(_ reminder: Reminder) -> DateComponents { trigger(reminder.day, reminder.time) }

    static func trigger(_ date: Day, _ time: ClockTime) -> DateComponents {
        let (year, month, day) = date.parts
        // Without a time zone, so 10:00 stays 10:00 on a trip. The phone itself may use another calendar.
        return DateComponents(
            calendar: Calendar(identifier: .gregorian), year: year, month: month, day: day,
            hour: time.minutes / 60, minute: time.minutes % 60)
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
