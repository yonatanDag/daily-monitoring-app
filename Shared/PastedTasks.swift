import Foundation

/// Many tasks from one text, a task on each line. A line that ends with ":" names the list of the lines after it.
struct PastedTasks: Equatable {
    struct Line: Equatable {
        let title: String
        /// nil when no list was named, so the person's choice counts.
        let list: String?
        let schedule: Schedule
        let time: ClockTime?
        let importance: Int?
        /// Who has to answer and when to check, when the line says that it waits.
        var waiting: Waiting?
    }

    static let generalList = "כללי"
    private(set) var lines: [Line] = []

    init(_ text: String, today: Day, now: ClockTime) {
        var list: String?
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = QuickText.clean(Self.withoutMark(String(raw)))
            guard !line.isEmpty else { continue }
            if line.hasSuffix(":") {
                let name = QuickText.clean(String(line.dropLast()))
                if !name.isEmpty { list = name }
                continue
            }
            if let waits = WaitingLine(line, today: today, now: now) {
                let found = QuickText(waits.task, today: today, now: now)
                if !found.title.isEmpty {
                    let schedule = found.schedule ?? waits.rest.schedule ?? .unplanned
                    lines.append(Line(
                        title: found.title, list: list, schedule: schedule,
                        // The day and the time can come from two places, and a time needs a day.
                        time: schedule.day == nil ? nil : found.time ?? waits.rest.time, importance: found.importance ?? waits.rest.importance,
                        waiting: Waiting(from: waits.from, since: today, checkOn: waits.checkOn)))
                    continue
                }
            }
            let found = QuickText(line, today: today, now: now)
            // A line such as "מחר" has nothing left for a name, so it stays as it is.
            if found.title.isEmpty {
                lines.append(Line(title: line, list: list, schedule: .unplanned, time: nil, importance: nil))
            } else {
                lines.append(Line(title: found.title, list: list, schedule: found.schedule ?? .unplanned, time: found.time, importance: found.importance))
            }
        }
    }

    /// Removes the bullet, box or number of a copied list. "10:00" and "3.5" are not numbers of a list.
    private static func withoutMark(_ line: String) -> String {
        let marks = #"^[\s\u200E\u200F]*(?:[-–•*·◦▪☐○]\s*)?(?:\[ ?\]\s*)?(?:\d{1,3}[.)]\s+)?"#
        return line.replacingOccurrences(of: marks, with: "", options: .regularExpression)
    }
}

extension AppData {
    /// An open task with the same name, in the named list if there is one.
    func openTask(like line: PastedTasks.Line) -> Int? {
        tasks.firstIndex { task in
            !task.isDone && QuickText.clean(task.title) == line.title
                && (line.list == nil || line.list == list(task.listID)?.name ?? PastedTasks.generalList)
        }
    }

    /// - Parameter importance: for new tasks whose line does not say it.
    /// Adds the tasks in their order, and the lists that do not exist yet.
    /// A task that is already there is not added again. It gets the day and the importance of its line.
    mutating func add(_ pasted: PastedTasks, to listID: String?, importance: Int? = nil, at date: Date = .now) {
        for (index, line) in pasted.lines.enumerated() {
            if let known = openTask(like: line) {
                if let importance = line.importance { tasks[known].importance = importance }
                if line.schedule != .unplanned {
                    reschedule(tasks[known].id, to: line.schedule)
                    if let time = line.time { tasks[known].time = time }
                }
                if let waiting = line.waiting {
                    // A task that waits already keeps the day it started.
                    var merged = tasks[known].waiting ?? waiting
                    merged.from = waiting.from ?? merged.from
                    merged.checkOn = waiting.checkOn ?? merged.checkOn
                    tasks[known].waiting = merged
                }
                continue
            }
            let list = line.list.map { self.listID(named: $0) } ?? listID
            // Tasks sort by the moment they were written.
            tasks.append(TaskItem(
                title: line.title, listID: list, schedule: line.schedule, time: line.time,
                createdAt: date.addingTimeInterval(Double(index) / 1000), importance: line.importance ?? importance, waiting: line.waiting))
        }
    }

    private mutating func listID(named name: String) -> String? {
        if name == PastedTasks.generalList { return nil }
        if let list = lists.first(where: { $0.name == name }) { return list.id }
        let list = TaskList(name: name, color: nextColor)
        lists.append(list)
        return list.id
    }
}
