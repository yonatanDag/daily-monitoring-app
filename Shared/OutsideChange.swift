import Foundation

/// One change that came from Todoist, with the way back.
struct OutsideChange: Codable, Equatable, Identifiable, Sendable {
    enum Kind { case added, edited, done, reopened, deleted }

    var id = UUID().uuidString
    var date: Date
    var before: TaskItem?
    var after: TaskItem?
    var isUndone = false

    var title: String { (after ?? before)?.title ?? "" }

    var kind: Kind {
        guard let before else { return .added }
        guard let after else { return .deleted }
        if before.isDone != after.isDone { return after.isDone ? .done : .reopened }
        return Set(after.log).isSubset(of: before.log) ? .edited : .done
    }

    var name: String {
        switch kind {
        case .added: "משימה חדשה"
        case .edited: "שינוי"
        case .done: "בוצע"
        case .reopened: "נפתחה מחדש"
        case .deleted: "נמחקה"
        }
    }

    /// Each detail that changed, in a line of its own.
    func lines(_ data: AppData, today: Day) -> [String] {
        guard let after else { return [] }
        func list(_ task: TaskItem) -> String { data.listName(task.listID) }
        func when(_ task: TaskItem) -> String { AgentMessage.when(task, today: today) ?? "בלי תאריך" }
        let old = before ?? TaskItem(title: after.title)
        var lines: [String] = []
        if old.title != after.title { lines.append("השם הקודם: \(old.title)") }
        if old.schedule != after.schedule || old.time != after.time {
            lines.append(before == nil ? "מועד: \(when(after))" : "מועד: \(when(old)), עכשיו \(when(after))")
        }
        if before != nil, old.schedule == after.schedule {
            lines += Set(after.log).subtracting(old.log).sorted().map { "סומן על: \(AgentMessage.date($0))" }
        }
        if old.repeats != after.repeats { lines.append("חזרה: \(HebrewText.repeats(after.repeats))") }
        if before == nil || old.listID != after.listID { lines.append("רשימה: \(list(after))") }
        if old.importance != after.importance { lines.append("חשיבות: \(after.importance.map(String.init) ?? "לא נבחרה")") }
        if old.waiting != after.waiting {
            lines.append(after.waiting?.summary(today: today) ?? "כבר לא מחכה לתשובה")
            if let day = after.waiting?.checkOn, day != old.waiting?.checkOn { lines.append("לבדוק שוב: \(AgentMessage.date(day))") }
        }
        if old.note != after.note { lines.append(after.note.isEmpty ? "ההערה נמחקה" : "הערה: \(after.note.prefix(200))") }
        return lines
    }

    /// Puts back only what this change did. What the person changed since then stays.
    func undo(in data: inout AppData) {
        guard let before else {
            data.tasks.removeAll { $0.id == after?.id }
            return
        }
        guard let after else {
            if data.task(before.id) == nil { data.tasks.append(before) }
            return
        }
        guard let index = data.tasks.firstIndex(where: { $0.id == before.id }) else { return }
        func back<T: Equatable>(_ part: WritableKeyPath<TaskItem, T>) {
            if data.tasks[index][keyPath: part] == after[keyPath: part] { data.tasks[index][keyPath: part] = before[keyPath: part] }
        }
        back(\.title)
        back(\.note)
        back(\.listID)
        back(\.importance)
        back(\.waiting)
        back(\.steps)
        // These belong together: half of them would make a date without its rule.
        let task = data.tasks[index]
        if (task.schedule, task.time, task.repeats, task.isDone, task.log, task.missed)
            == (after.schedule, after.time, after.repeats, after.isDone, after.log, after.missed) {
            back(\.schedule)
            back(\.time)
            back(\.repeats)
            back(\.repeatsFrom)
            back(\.isDone)
            back(\.doneOn)
            back(\.log)
            back(\.missed)
            back(\.earlierSteps)
        }
    }

    func canUndo(_ data: AppData) -> Bool {
        var new = data
        undo(in: &new)
        return !isUndone && new != data
    }
}
