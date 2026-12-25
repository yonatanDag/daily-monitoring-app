import Foundation

/// Finds a day and a time inside a sentence: "להתקשר לרופא מחר ב-10:00".
struct QuickText: Equatable {
    /// The text without the parts that were understood.
    var title: String
    var schedule: Schedule?
    var time: ClockTime?
    var importance: Int?
    /// Where the understood parts are, for coloring.
    var found: [NSRange] = []

    init(_ text: String, today: Day, now: ClockTime) {
        let source = text as NSString

        if let (range, schedule) = Self.findDay(in: source, today: today) {
            self.schedule = schedule
            found.append(range)
        }
        // A time needs a day, so it cannot go with "this week".
        if schedule == nil || schedule?.day != nil,
           let (range, time) = Self.findTime(in: source, day: found.first) {
            self.time = time
            found.append(range)
            if schedule == nil { schedule = .day(time > now ? today : today + 1) }
        }

        // "חשיבות 4"
        let words = Self.before + #"חשיבות\s*:?\s*([1-5])"# + Self.after + #"(?![:.,]\d)"#
        if let match = Self.firstMatch(words, in: source) {
            importance = Self.number(match, 1, source)
            found.append(match.range)
        }

        found.sort { $0.location < $1.location }
        var rest = source
        for range in found.reversed() { rest = rest.replacingCharacters(in: range, with: " ") as NSString }
        title = Self.clean(rest as String)
    }

    static func clean(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .replacingOccurrences(of: " ,", with: ",")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
    }

    // A word must stand alone, so "מחר" is not found inside "מחרתיים" or "למחרת".
    private static let before = #"(?<![\p{L}\p{N}])"#
    private static let after = #"(?![\p{L}\p{N}])"#

    private static func findDay(in text: NSString, today: Day) -> (NSRange, Schedule)? {
        let names = HebrewText.weekdays.joined(separator: "|")
        let patterns: [(String, (String) -> Schedule)] = [
            ("היום", { _ in .day(today) }),
            ("מחרתיים", { _ in .day(today + 2) }),
            ("מחר", { _ in .day(today + 1) }),
            ("[בה]שבוע הבא", { _ in .week(today.weekStart + 7) }),
            ("השבוע", { _ in .week(today.weekStart) }),
            ("ביום (?:\(names))|בשבת", { word in
                let weekday = HebrewText.weekdays.firstIndex { word.hasSuffix($0) } ?? 6
                let distance = (weekday - today.weekday + 7) % 7
                // The name of today's weekday means the next one.
                return .day(today + (distance == 0 ? 7 : distance))
            }),
        ]
        for (pattern, schedule) in patterns {
            if let match = firstMatch("\(before)(?:\(pattern))\(after)", in: text) {
                return (match.range, schedule(text.substring(with: match.range)))
            }
        }
        return nil
    }

    private static func findTime(in text: NSString, day: NSRange?) -> (NSRange, ClockTime)? {
        let part = #"(?:\s+(בבוקר|בצהריים|אחרי הצהריים|בערב|בלילה))?"#
        // "ב-10:00", "ב10:00", "בשעה 10:00", "בשעה 10"
        let clear = before + #"(?:ב\s?[-־–]?\s?(\d{1,2}):(\d{2})|בשעה\s+(\d{1,2})(?::(\d{2}))?)"# + part + after
        if let match = firstMatch(clear, in: text) {
            let hour = number(match, 1, text) ?? number(match, 3, text)
            let minute = number(match, 2, text) ?? number(match, 4, text) ?? 0
            return time(hour, minute, part: string(match, 5, text)).map { (match.range, $0) }
        }
        // "ב-10" alone is often a price or an amount, so it counts only right after the day.
        guard let day else { return nil }
        let bare = #"\G\s+ב[-־–]?(\d{1,2})"# + part + after + #"(?![:.,]\d)"#
        let start = NSMaxRange(day)
        guard let match = firstMatch(bare, in: text, from: start) else { return nil }
        return time(number(match, 1, text), 0, part: string(match, 2, text)).map { (match.range, $0) }
    }

    private static func time(_ hour: Int?, _ minute: Int, part: String?) -> ClockTime? {
        guard var hour else { return nil }
        switch part {
        case "בצהריים" where hour < 11, "אחרי הצהריים" where hour < 12: hour += 12
        case "בערב" where hour < 12: hour += 12
        case "בלילה" where (8..<12).contains(hour): hour += 12
        case "בלילה" where hour == 12: hour = 0
        default: break
        }
        return ClockTime(hour: hour, minute: minute)
    }

    private static func firstMatch(_ pattern: String, in text: NSString, from start: Int = 0) -> NSTextCheckingResult? {
        let range = NSRange(location: start, length: text.length - start)
        return try? NSRegularExpression(pattern: pattern)
            .firstMatch(in: text as String, options: .withTransparentBounds, range: range)
    }

    private static func string(_ match: NSTextCheckingResult, _ group: Int, _ text: NSString) -> String? {
        let range = match.range(at: group)
        return range.location == NSNotFound ? nil : text.substring(with: range)
    }

    private static func number(_ match: NSTextCheckingResult, _ group: Int, _ text: NSString) -> Int? {
        string(match, group, text).flatMap { Int($0) }
    }
}
