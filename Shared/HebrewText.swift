import Foundation

enum HebrewText {
    static let weekdays = ["ראשון", "שני", "שלישי", "רביעי", "חמישי", "שישי", "שבת"]
    static let weekdayLetters = ["א", "ב", "ג", "ד", "ה", "ו", "ש"]
    static let months = ["ינואר", "פברואר", "מרץ", "אפריל", "מאי", "יוני", "יולי", "אוגוסט", "ספטמבר", "אוקטובר", "נובמבר", "דצמבר"]

    static func weekday(_ day: Day) -> String { weekdays[day.weekday] }

    /// "24 בדצמבר"
    static func dayAndMonth(_ day: Day) -> String {
        "\(day.parts.day) ב\(months[day.parts.month - 1])"
    }

    /// "20 עד 26 בדצמבר", or "27 בדצמבר עד 2 בינואר"
    static func weekRange(_ start: Day) -> String {
        let end = start + 6
        let first = start.parts.month == end.parts.month ? "\(start.parts.day)" : dayAndMonth(start)
        return "\(first) עד \(dayAndMonth(end))"
    }

    /// "היום", "מחר", "שבת", or a date when it is a week or more away.
    static func name(_ day: Day, today: Day) -> String {
        switch day.number - today.number {
        case 0: "היום"
        case 1: "מחר"
        case 2...6: weekday(day)
        default: "\(day.parts.day).\(day.parts.month)"
        }
    }

    static func weekName(_ start: Day, today: Day) -> String {
        switch (start.number - today.weekStart.number) / 7 {
        case 0: "השבוע"
        case 1: "השבוע הבא"
        case -1: "השבוע שעבר"
        default: "שבוע \(start.parts.day).\(start.parts.month)"
        }
    }

    /// The short text at the end of a row. An open task from the past reads as now.
    static func when(_ task: TaskItem, today: Day) -> String? {
        if task.needsCheck(on: today) { return "היום" }
        switch task.schedule {
        case .unplanned:
            return nil
        case .week(let start):
            return weekName(max(start, today.weekStart), today: today)
        case .day(let day):
            let name = name(max(day, today), today: today)
            guard let time = task.time else { return name }
            return day <= today ? time.text : "\(name) \(time.text)"
        }
    }

    static func left(_ count: Int) -> String {
        count == 1 ? "נשארה 1" : "נשארו \(count)"
    }

    static func waiting(_ count: Int) -> String {
        count == 1 ? "אחת מחכה לתשובה" : "\(count) מחכות לתשובה"
    }

    static func repeats(_ rule: RepeatRule?) -> String {
        switch rule {
        case nil: "לא חוזר"
        case .daily: "כל יום"
        case .weekly: "כל שבוע"
        }
    }
}

extension TaskItem {
    /// True for a task of today with a time. Its time is shown in blue.
    func isNow(_ today: Day) -> Bool {
        guard waiting == nil, time != nil, let day = schedule.day else { return false }
        return day <= today
    }
}
