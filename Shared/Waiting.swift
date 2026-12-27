import Foundation

/// The person did their part, and now someone else has to answer.
struct Waiting: Codable, Hashable, Sendable {
    /// Who has to answer, when the person wrote it.
    var from: String?
    /// The day of the first request. It stays also after asking again.
    var since: Day
    /// The last time the person asked again. The days count from here.
    var askedAgain: Day?
    /// The day on which the task comes back to today.
    var checkOn: Day?

    /// "מחכה הרבה זמן" comes after this many days, unless the person chose another number.
    static let regularLimit = 7
    static let regularTime = ClockTime(hour: 10, minute: 0)!

    func days(on today: Day) -> Int { max(0, today.number - (askedAgain ?? since).number) }

    /// The day to check has come.
    func isDue(on today: Day) -> Bool { checkOn.map { $0 <= today } ?? false }

    /// A day to check counts instead of the number of days.
    func isLong(on today: Day, limit: Int) -> Bool { checkOn == nil && days(on: today) >= limit }

    static func daysText(_ days: Int) -> String {
        switch days {
        case 0: "מהיום"
        case 1: "יום אחד"
        case 2: "יומיים"
        default: "\(days) ימים"
        }
    }
}

extension TaskItem {
    /// It waits for someone else, so it is not among the things to do: not in the days, the lists or the widgets.
    func isAway(on today: Day) -> Bool { waiting.map { !$0.isDue(on: today) } ?? false }

    /// It came back to today, to see whether there is an answer.
    func needsCheck(on today: Day) -> Bool { !isDone && waiting?.isDue(on: today) == true }
}

extension AppData {
    var waitingLimit: Int { waitingDays ?? Waiting.regularLimit }

    func isLong(_ task: TaskItem, today: Day) -> Bool {
        task.waiting?.isLong(on: today, limit: waitingLimit) ?? false
    }

    /// What waits for an answer: the ones that wait long first, and then by the number of days.
    /// - Parameter keeping: tasks that were ticked a moment ago and still show in their place.
    func waitingTasks(today: Day, keeping: Set<String> = []) -> [TaskItem] {
        func rank(_ task: TaskItem) -> (Int, Int, Date) {
            (isLong(task, today: today) ? 0 : 1, -(task.waiting?.days(on: today) ?? 0), task.createdAt)
        }
        return tasks
            .filter { $0.isAway(on: today) && (!$0.isDone || keeping.contains($0.id)) }
            .sorted { rank($0) < rank($1) }
    }

    // MARK: Changes

    mutating func startWaiting(_ id: String, today: Day) {
        guard let index = tasks.firstIndex(where: { $0.id == id }), !tasks[index].isDone, tasks[index].waiting == nil else { return }
        tasks[index].waiting = Waiting(since: today)
    }

    /// "ענו לי": a regular task again, on the day it had.
    mutating func gotAnswer(_ id: String) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].waiting = nil
    }

    /// "עוד לא ענו"
    mutating func checkAgain(_ id: String, on day: Day) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].waiting?.checkOn = day
    }

    /// "פניתי שוב"
    mutating func askedAgain(_ id: String, today: Day) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].waiting?.askAgain(today: today)
    }
}

extension Waiting {
    /// The count starts again and the first day is kept. A day to check that already came is over.
    mutating func askAgain(today: Day) {
        askedAgain = today
        if isDue(on: today) { checkOn = nil }
    }
}

/// The one notification of a day about everything that waits.
struct WaitingNotice: Equatable, Sendable {
    /// How many days are planned ahead, each with its own numbers, so they are right also when the app is not opened.
    static let days = 14
    private static let prefix = "waiting|"

    let day: Day
    let time: ClockTime
    let title: String
    let body: String

    var id: String { Self.prefix + day.iso }
    var stamp: String { [time.text, title, body].joined(separator: "|") }

    static func isNotice(_ id: String) -> Bool { id.hasPrefix(prefix) }

    /// True when a notice on the screen is from an earlier day, or nothing waits any more.
    static func isOver(_ id: String, _ data: AppData, today: Day) -> Bool {
        guard isNotice(id), let day = Day(iso: String(id.dropFirst(prefix.count))) else { return false }
        return day < today || !data.tasks.contains { !$0.isDone && $0.waiting != nil }
    }

    static func plan(_ data: AppData, today: Day, now: ClockTime) -> [WaitingNotice] {
        guard data.remindersOff != true else { return [] }
        let time = data.waitingTime ?? Waiting.regularTime
        return (0..<days).compactMap { offset in
            let day = today + offset
            guard (day, time) > (today, now) else { return nil }
            return notice(data, day: day, time: time)
        }
    }

    /// Without the daily reminder, only the day to check itself notifies.
    private static func notice(_ data: AppData, day: Day, time: ClockTime) -> WaitingNotice? {
        let isDaily = data.waitingReminderOff != true
        let due = data.tasks.filter { $0.needsCheck(on: day) && (isDaily || $0.waiting?.checkOn == day) }.sorted(by: WeekPlan.order)
        let away = isDaily ? data.waitingTasks(today: day) : []
        guard !due.isEmpty || !away.isEmpty else { return nil }

        let title: String
        if due.isEmpty {
            title = away.count == 1 ? "דבר אחד מחכה לתשובה" : "\(away.count) דברים מחכים לתשובה"
        } else {
            let check = due.count == 1 ? "לבדוק אם ענו: \(name(due[0]))" : "לבדוק אם ענו על \(due.count) דברים"
            let rest = away.isEmpty ? "" : away.count == 1 ? ", ועוד אחד מחכה" : ", ועוד \(away.count) מחכים"
            title = check + rest
        }
        // Everything by name, the ones to check first.
        let lines = due.map { (away.isEmpty ? "" : "לבדוק היום: ") + line($0, day) } + away.map { line($0, day) }
        return WaitingNotice(day: day, time: time, title: title, body: lines.joined(separator: "\n"))
    }

    private static func name(_ task: TaskItem) -> String { task.waiting?.from ?? task.title }

    /// "הקבלן, 9 ימים: לקבל הצעת מחיר"
    private static func line(_ task: TaskItem, _ day: Day) -> String {
        let days = Waiting.daysText(task.waiting?.days(on: day) ?? 0)
        guard let from = task.waiting?.from else { return "\(task.title), \(days)" }
        return "\(from), \(days): \(task.title)"
    }
}
