import Foundation

/// All open tasks as a clear text with every detail, to paste into a chat. It only reads the tasks.
enum TasksText {
    static func text(_ data: AppData, today: Day) -> String {
        let tasks = data.openTasks(in: .all, order: .byDate, today: today, withWaiting: true)
        // A task whose list is missing belongs to the general list, so no task is left out.
        let groups = ([nil] + data.lists).map { list in
            (name: list?.name ?? PastedTasks.generalList, tasks: tasks.filter { data.list($0.listID)?.id == list?.id })
        }
        let count = tasks.count == 1 ? "משימה פתוחה אחת" : "\(tasks.count) משימות פתוחות"
        var parts = ["המשימות שלי, נכון ל\(AgentMessage.date(today)) \(today.parts.year)\n\(count)"]
        // One count for all lists, so that each task can be named by its number.
        var number = 0
        for group in groups where !group.tasks.isEmpty {
            parts.append("רשימה: \(group.name) (\(group.tasks.count))")
            for task in group.tasks {
                number += 1
                parts.append(text(task, number: number, today: today))
            }
        }
        return parts.joined(separator: "\n\n")
    }

    /// A line for the name, and a line for each detail that the task has.
    private static func text(_ task: TaskItem, number: Int, today: Day) -> String {
        var lines = ["\(number). \(task.title)"]
        if var when = AgentMessage.when(task, today: today) {
            if let day = task.schedule.day, day.parts.year != today.parts.year { when += " (\(day.parts.year))" }
            lines.append("   מועד: \(when)")
        }
        if let rule = task.repeats { lines.append("   חזרה: \(HebrewText.repeats(rule))") }
        if let importance = task.importance { lines.append("   חשיבות: \(importance) מתוך 5") }
        if let waiting = task.waiting {
            var text = "   מחכה לתשובה"
            if let from = waiting.from { text += " מ: \(from)" }
            text += ", מאז \(HebrewText.dayAndMonth(waiting.since))"
            if let again = waiting.askedAgain { text += ", פנייה נוספת ב-\(HebrewText.dayAndMonth(again))" }
            if let check = waiting.checkOn { text += ", לבדוק שוב ב-\(HebrewText.dayAndMonth(check))" }
            lines.append(text)
        }
        let note = AgentMessage.clean(task.note).split(whereSeparator: \.isNewline)
        if note.count == 1 {
            lines.append("   פירוט: \(note[0])")
        } else if !note.isEmpty {
            lines.append("   פירוט:")
            lines += note.map { "   \($0)" }
        }
        if !task.steps.isEmpty {
            lines.append("   צעדים:")
            lines += task.steps.map { "   - \($0.title)\($0.isDone ? " (כבר בוצע)" : "")" }
        }
        return lines.joined(separator: "\n")
    }
}
