import Foundation

extension Waiting {
    /// "מחכה לתשובה מ: הקבלן, מאז 15 בדצמבר, 9 ימים". After asking again both days are in it.
    func summary(today: Day) -> String {
        var text = "מחכה לתשובה"
        if let from { text += " מ: \(from)" }
        text += ", מאז \(HebrewText.dayAndMonth(since))"
        if let askedAgain { text += ", פנייה נוספת ב-\(HebrewText.dayAndMonth(askedAgain))" }
        let days = days(on: today)
        return days == 0 ? text : "\(text), \(Self.daysText(days))"
    }
}

/// Finds "מחכה לבנק לבדוק ב-10.1" at the end of a pasted line.
struct WaitingLine {
    /// The line up to there.
    let task: String
    /// What came after it and belongs to the task, such as "חשיבות 4".
    let rest: QuickText
    let from: String?
    let checkOn: Day?

    init?(_ line: String, today: Day, now: ClockTime) {
        let edge = #"(?<![\p{L}\p{N}])"#
        guard let start = line.range(of: edge + #"מחכה\s+(?=ל)"#, options: .regularExpression) else { return nil }
        task = QuickText.clean(String(line[..<start.lowerBound]))
        guard !task.isEmpty else { return nil }
        var tail = String(line[start.upperBound...])

        var checkOn: Day?
        var afterCheck = ""
        if let check = tail.range(of: edge + #"לבדוק(?:\s+שוב)?(?=\s)"#, options: .regularExpression),
           let found = Self.day(in: String(tail[check.upperBound...]), today: today, now: now) {
            (checkOn, afterCheck) = found
            tail = String(tail[..<check.lowerBound])
        }
        self.checkOn = checkOn

        // A day or an importance after the name belongs to the task.
        let named = QuickText(tail, today: today, now: now)
        var rest = QuickText(afterCheck, today: today, now: now)
        rest.schedule = named.schedule ?? rest.schedule
        rest.time = named.time ?? rest.time
        rest.importance = named.importance ?? rest.importance
        self.rest = rest
        from = Self.name(named.title)
    }

    /// "לבנק" is "בנק", and "לתשובה מהבנק" is "הבנק". "לתשובה" alone names nobody.
    private static func name(_ text: String) -> String? {
        let answer = #"^ל(?:תשובה|מענה)(?![\p{L}\p{N}])\s*(?:של\s+|מאת\s+|מ[-־:]?\s*)?"#
        let someone = #"^ל[-־:]?\s*"#
        let pattern = text.range(of: answer, options: .regularExpression) == nil ? someone : answer
        let name = QuickText.clean(text.replacingOccurrences(of: pattern, with: "", options: .regularExpression))
        return name.isEmpty ? nil : name
    }

    /// The day right after "לבדוק": "ב-10.1", "ב-10.1.27", or a word such as "מחר". Also returns the text after it.
    private static func day(in text: String, today: Day, now: ClockTime) -> (Day, String)? {
        let number = #"^\s+(?:ב[-־–]?\s?|בתאריך\s+)?(\d{1,2})[./](\d{1,2})(?:[./](\d{4}|\d{2}))?(?![\d:])"#
        let source = text as NSString
        if let match = try? NSRegularExpression(pattern: number)
            .firstMatch(in: text, range: NSRange(location: 0, length: source.length)) {
            func part(_ group: Int) -> Int? {
                let range = match.range(at: group)
                return range.location == NSNotFound ? nil : Int(source.substring(with: range))
            }
            guard let day = part(1), let month = part(2) else { return nil }
            let rest = source.substring(from: NSMaxRange(match.range))
            func date(_ year: Int) -> Day? { Day(iso: String(format: "%04d-%02d-%02d", year, month, day)) }
            if let year = part(3) { return date(year < 100 ? 2000 + year : year).map { ($0, rest) } }
            // Without a year it is the next one with this date.
            let year = today.parts.year
            return [date(year), date(year + 1)].compactMap(\.self).first { $0 >= today }.map { ($0, rest) }
        }
        let words = QuickText(text, today: today, now: now)
        guard let day = words.schedule?.day, let place = words.found.first,
              // Only right after the word, so "לבדוק את המסמך מחר" is not a day to check.
              source.substring(to: place.location).allSatisfy(\.isWhitespace) else { return nil }
        return (day, source.substring(from: NSMaxRange(place)))
    }
}
