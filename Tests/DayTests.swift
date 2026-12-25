import XCTest

final class DayTests: XCTestCase {
    func testWeekRunsFromSundayToSaturday() throws {
        let saturday = try XCTUnwrap(Day(iso: "2026-01-03"))
        XCTAssertEqual(saturday.weekday, 6)
        XCTAssertEqual(saturday.weekStart.iso, "2025-12-28")
        XCTAssertEqual((saturday + 1).weekday, 0)
        XCTAssertEqual((saturday + 1).weekStart.iso, "2026-01-04")
    }

    func testMatchesTheCalendarForManyYears() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = Day(year: 2023, month: 12, day: 1)
        for offset in 0..<3000 {
            let day = start + offset
            let date = Date(timeIntervalSince1970: Double(day.number) * 86_400)
            let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
            XCTAssertEqual(day.parts.year, parts.year)
            XCTAssertEqual(day.parts.month, parts.month)
            XCTAssertEqual(day.parts.day, parts.day)
            XCTAssertEqual(day.weekday + 1, parts.weekday)
        }
    }

    func testSaturdayNightBecomesSunday() throws {
        let calendar = try jerusalem()
        let late = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 1, day: 3, hour: 23, minute: 59)))
        XCTAssertEqual(Day(late, calendar: calendar).iso, "2026-01-03")
        XCTAssertEqual(Day(late.addingTimeInterval(60), calendar: calendar).iso, "2026-01-04")
    }

    func testClockChangesKeepTheDay() throws {
        let calendar = try jerusalem()
        // Israel moves the clock on 27 March and 25 October 2026.
        for iso in ["2026-03-26", "2026-03-27", "2026-03-28", "2026-10-24", "2026-10-25", "2026-10-26"] {
            let day = try XCTUnwrap(Day(iso: iso))
            XCTAssertEqual(Day(day.date(calendar: calendar), calendar: calendar), day)
        }
    }

    func testRejectsDaysThatDoNotExist() {
        XCTAssertNil(Day(iso: "2026-02-30"))
        XCTAssertNil(Day(iso: "2026-2-3"))
        XCTAssertNil(Day(iso: "tomorrow"))
        XCTAssertNotNil(Day(iso: "2028-02-29"))
    }

    func testNames() throws {
        let thursday = try XCTUnwrap(Day(iso: "2026-12-31"))
        XCTAssertEqual(HebrewText.name(thursday, today: thursday), "היום")
        XCTAssertEqual(HebrewText.name(thursday + 1, today: thursday), "מחר")
        XCTAssertEqual(HebrewText.name(thursday + 2, today: thursday), "שבת")
        XCTAssertEqual(HebrewText.name(thursday + 7, today: thursday), "7.1")
        XCTAssertEqual(HebrewText.weekRange(thursday.weekStart), "27 בדצמבר עד 2 בינואר")
        XCTAssertEqual(HebrewText.weekRange(thursday.weekStart - 7), "20 עד 26 בדצמבר")
        XCTAssertEqual(HebrewText.weekName(thursday.weekStart + 7, today: thursday), "השבוע הבא")
    }

    private func jerusalem() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Jerusalem"))
        return calendar
    }
}
