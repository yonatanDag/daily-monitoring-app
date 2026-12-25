import Foundation

/// A calendar day without a time or a time zone. Kept as a day count, so adding days is plain
/// arithmetic and clock changes cannot move a task to another day. Saved as "2026-12-24".
struct Day: Hashable, Comparable, Sendable {
    /// Days since 1 January 1970.
    let number: Int

    init(number: Int) {
        self.number = number
    }

    init(_ date: Date, calendar: Calendar = .gregorianHere) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    init(year: Int, month: Int, day: Int) {
        let y = month <= 2 ? year - 1 : year
        let era = y / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        number = era * 146_097 + dayOfEra - 719_468
    }

    init?(iso: String) {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
        // Rejects days that do not exist, such as 30 February.
        guard self.iso == iso else { return nil }
    }

    var parts: (year: Int, month: Int, day: Int) {
        let z = number + 719_468
        let era = z / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let m = (5 * dayOfYear + 2) / 153
        let month = m < 10 ? m + 3 : m - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, dayOfYear - (153 * m + 2) / 5 + 1)
    }

    var iso: String {
        let (year, month, day) = parts
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Sunday is 0 and Saturday is 6.
    var weekday: Int { (number + 4) % 7 }

    /// The Sunday that starts this day's week.
    var weekStart: Day { self - weekday }

    func date(calendar: Calendar = .gregorianHere) -> Date {
        let (year, month, day) = parts
        // Noon exists on every day, also when the clock changes.
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    static func < (a: Day, b: Day) -> Bool { a.number < b.number }
    static func + (day: Day, count: Int) -> Day { Day(number: day.number + count) }
    static func - (day: Day, count: Int) -> Day { Day(number: day.number - count) }
}

extension Day: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let day = Day(iso: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a day")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(iso)
    }
}

extension Calendar {
    /// The person's time zone, always with Gregorian dates.
    static var gregorianHere: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }
}

/// A time of day, saved as "18:00".
struct ClockTime: Hashable, Comparable, Sendable {
    let minutes: Int

    init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        minutes = hour * 60 + minute
    }

    init(_ date: Date, calendar: Calendar = .gregorianHere) {
        minutes = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }

    var text: String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    /// This time today, for a time picker.
    var date: Date {
        Calendar.gregorianHere.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
    }

    static func < (a: ClockTime, b: ClockTime) -> Bool { a.minutes < b.minutes }
}

extension ClockTime: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let parts = try container.decode(String.self).split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, let time = ClockTime(hour: parts[0], minute: parts[1]) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a time")
        }
        self = time
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }
}
