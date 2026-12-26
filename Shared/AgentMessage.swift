import Foundation

/// Tasks as a message that can be pasted into a chat with an agent.
enum AgentMessage {
    static func text(for task: TaskItem, list: String, today: Day) -> String {
        var about = "המשימה: \(task.title)\nרשימה: \(list)"
        if let when = when(task, today: today) { about += "\nמועד: \(when)" }
        if let importance = task.importance { about += "\nחשיבות: \(importance) מתוך 5" }
        // An agent often does not know the date.
        about += "\nהתאריך היום: \(date(today)) \(today.parts.year)"
        var parts = ["אשמח לעזרה במשימה אחת. המטרה היא לסיים אותה, או להשאיר לי כמה שפחות.", about]
        let note = clean(task.note)
        if !note.isEmpty { parts.append("פרטים:\n\(note)") }
        if !task.steps.isEmpty {
            let steps = task.steps.map { "- \($0.title)\($0.isDone ? " (כבר בוצע)" : "")" }
            parts.append("צעדים:\n" + steps.joined(separator: "\n"))
        }
        parts.append("""
            איך לעבוד:
            1. להתחיל מיד. אם חסר פרט שבלעדיו אי אפשר להתקדם, לשאול הכול בהודעה אחת ולהציע תשובה לכל שאלה. בכל השאר לבחור את האפשרות הסבירה ולכתוב מה נבחר.
            \(rules(from: 2))
            """)
        parts.append(ending(list: list))
        return parts.joined(separator: "\n\n")
    }

    /// Many tasks in one message. The agent finds what it can take over.
    static func text(for tasks: [TaskItem], data: AppData, today: Day) -> String {
        func name(_ task: TaskItem) -> String { data.list(task.listID)?.name ?? PastedTasks.generalList }
        // Lists in the order in which their first task comes.
        var names: [String] = []
        for task in tasks where !names.contains(name(task)) { names.append(name(task)) }
        let groups = names.map { list in
            "\(list):\n" + tasks.filter { name($0) == list }.map { line($0, today: today) }.joined(separator: "\n")
        }
        return [
            "אלה המשימות הפתוחות שלי. המטרה היא להוריד ממני כמה שיותר מהן.\nהתאריך היום: \(date(today)) \(today.parts.year)",
            groups.joined(separator: "\n\n"),
            """
            איך לעבוד:
            1. לחלק בקצרה לשלוש קבוצות: מה אפשר לעשות במקומי, מה אפשר להכין כך שיישאר לי צעד קצר, ומה רק אני יכול לעשות.
            2. להתחיל מיד במשימה החשובה ביותר מהקבוצה הראשונה, ולהמשיך לפי חשיבות ומועד. אם חסרים פרטים, לשאול הכול בהודעה אחת ולהציע תשובה לכל שאלה.
            \(rules(from: 3))
            """,
            ending(list: names.first ?? PastedTasks.generalList),
        ].joined(separator: "\n\n")
    }

    private static func rules(from first: Int) -> String {
        [
            "לבצע ולא רק להסביר: לחפש, להשוות, לחשב, ולנסח הודעות ומסמכים מוכנים להעתקה.",
            "מידע שמשתנה, כמו מחירים ושעות פתיחה, לבדוק ולצרף קישור. אם אי אפשר לבדוק, לכתוב את זה ולא לנחש.",
            "לבקש אישור לפני שליחת הודעה, תשלום, הזמנה, קביעת פגישה, פרסום או מחיקה.",
            "לסיים בקצרה: קודם התוצאה, ואחריה מה נשאר.",
        ].enumerated().map { "\($0.offset + first). \($0.element)" }.joined(separator: "\n")
    }

    /// The form that "הוספת כמה משימות" reads.
    private static func ending(list: String) -> String {
        """
        אם נשארו דברים שרק אני יכול לעשות, לכתוב אותם בסוף בגוש טקסט נפרד להעתקה. שורה לכל משימה, קטנה וברורה, עם חשיבות מ-1 עד 5, ויום ושעה רק אם צריך. בדיוק בצורה הזאת:
        \(list):
        להתקשר ולאשר מחר ב-10:00 חשיבות 4
        לבחור אחת מההצעות חשיבות 3
        """
    }

    /// "- להזמין שולחן (מחר 10:00, חשיבות 4). ליד החלון. צעדים: להתקשר"
    private static func line(_ task: TaskItem, today: Day) -> String {
        let details = [HebrewText.when(task, today: today), task.importance.map { "חשיבות \($0)" }].compactMap(\.self)
        var text = "- \(task.title)"
        if !details.isEmpty { text += " (\(details.joined(separator: ", ")))" }
        let note = clean(task.note).split(whereSeparator: \.isNewline).joined(separator: ", ")
        if !note.isEmpty { text += ". \(note)" }
        let steps = task.steps.filter { !$0.isDone }.map(\.title)
        if !steps.isEmpty { text += ". צעדים: \(steps.joined(separator: ", "))" }
        return text
    }

    private static func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private static func date(_ day: Day) -> String { "יום \(HebrewText.weekday(day)), \(HebrewText.dayAndMonth(day))" }

    private static func when(_ task: TaskItem, today: Day) -> String? {
        switch task.schedule {
        case .unplanned: nil
        case .week(let start): "במהלך השבוע של \(HebrewText.weekRange(max(start, today.weekStart)))"
        case .day(let day): task.time.map { "\(date(day)), \($0.text)" } ?? date(day)
        }
    }
}
