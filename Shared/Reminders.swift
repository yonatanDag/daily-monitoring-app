import Foundation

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

/// Decides which notifications wait on the phone. `RemindersCenter.swift` hands them to iOS.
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

    /// The end of the name of a reminder that comes again after an hour.
    static let again = "again"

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

    static func trigger(_ reminder: Reminder) -> DateComponents { trigger(reminder.day, reminder.time) }

    static func trigger(_ date: Day, _ time: ClockTime) -> DateComponents {
        let (year, month, day) = date.parts
        // Without a time zone, so 10:00 stays 10:00 on a trip. The phone itself may use another calendar.
        return DateComponents(
            calendar: Calendar(identifier: .gregorian), year: year, month: month, day: day,
            hour: time.minutes / 60, minute: time.minutes % 60)
    }
}
