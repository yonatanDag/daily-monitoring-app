import Foundation

/// Many tasks from one text, a task on each line. A line that ends with ":" names the list of the lines after it.
struct PastedTasks: Equatable {
    struct Line: Equatable {
        let title: String
        /// nil when no list was named, so the person's choice counts.
        let list: String?
        let schedule: Schedule
        let time: ClockTime?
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
            let found = QuickText(line, today: today, now: now)
            // A line such as "מחר" has nothing left for a name, so it stays as it is.
            if found.title.isEmpty {
                lines.append(Line(title: line, list: list, schedule: .unplanned, time: nil))
            } else {
                lines.append(Line(title: found.title, list: list, schedule: found.schedule ?? .unplanned, time: found.time))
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
    /// Adds the tasks in their order, and the lists that do not exist yet.
    mutating func add(_ pasted: PastedTasks, to listID: String?, at date: Date = .now) {
        for (index, line) in pasted.lines.enumerated() {
            let list = line.list.map { self.listID(named: $0) } ?? listID
            // Tasks sort by the moment they were written.
            tasks.append(TaskItem(
                title: line.title, listID: list, schedule: line.schedule, time: line.time,
                createdAt: date.addingTimeInterval(Double(index) / 1000)))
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
