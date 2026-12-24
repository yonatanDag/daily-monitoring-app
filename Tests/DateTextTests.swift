import XCTest

final class DateTextTests: XCTestCase {
    func testWeekdayAndDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Jerusalem"))
        // 3 January 2026 is a Saturday, 4 January a Sunday.
        let saturday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 1, day: 3, hour: 23, minute: 59)))
        let sunday = saturday.addingTimeInterval(60)
        XCTAssertEqual(DateText.weekday(saturday, calendar: calendar), "Saturday")
        XCTAssertEqual(DateText.day(saturday, calendar: calendar), "3")
        XCTAssertEqual(DateText.weekday(sunday, calendar: calendar), "Sunday")
        XCTAssertEqual(DateText.day(sunday, calendar: calendar), "4")
    }
}
