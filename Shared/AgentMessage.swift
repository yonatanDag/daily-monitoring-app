import Foundation

/// A task as a message that can be pasted into a chat with an agent.
enum AgentMessage {
    static func text(for task: TaskItem, list: String, today: Day) -> String {
        var parts = ["אשמח לעזרה במשימה מהרשימה שלי.", "משימה: \(task.title)\nרשימה: \(list)"]
        if let when = when(task, today: today) { parts[1] += "\nמועד: \(when)" }
        if let importance = task.importance { parts[1] += "\nחשיבות: \(importance) מתוך 5" }
        let note = task.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty { parts.append("פרטים:\n\(note)") }
        if !task.steps.isEmpty {
            let steps = task.steps.map { "- \($0.title)\($0.isDone ? " (כבר בוצע)" : "")" }
            parts.append("צעדים:\n" + steps.joined(separator: "\n"))
        }
        // The answer ends in the form that "הוספת כמה משימות" reads.
        parts.append("""
            איך לעבוד:
            1. אם חסר מידע, לשאול אותי לפני שמתחילים.
            2. לבצע כל מה שאפשר בלי עזרה שלי.
            3. לבקש אישור לפני שליחת הודעה, תשלום, קביעת פגישה, פרסום או מחיקה.
            4. בסוף לכתוב בקצרה מה בוצע ומה לא.
            5. אם נשארו דברים שרק אני יכול לעשות, לכתוב אותם בגוש טקסט נפרד להעתקה: בשורה הראשונה "\(list):", ואחריה משימה אחת בכל שורה, בלי סימונים, ובסוף השורה חשיבות מ-1 עד 5, למשל "חשיבות 3".
            """)
        return parts.joined(separator: "\n\n")
    }

    private static func when(_ task: TaskItem, today: Day) -> String? {
        switch task.schedule {
        case .unplanned:
            return nil
        case .week(let start):
            return "במהלך השבוע של \(HebrewText.weekRange(max(start, today.weekStart)))"
        case .day(let day):
            let date = "יום \(HebrewText.weekday(day)), \(HebrewText.dayAndMonth(day))"
            return task.time.map { "\(date), \($0.text)" } ?? date
        }
    }
}
