import XCTest

final class QuickTextTests: XCTestCase {
    /// Thursday 24 December 2026, 14:00.
    private let today = Day(year: 2026, month: 12, day: 24)

    private func check(_ text: String, _ title: String, _ schedule: Schedule?, _ time: String? = nil, line: UInt = #line) {
        let result = QuickText(text, today: today, now: ClockTime(hour: 14, minute: 0)!)
        XCTAssertEqual(result.title, title, line: line)
        XCTAssertEqual(result.schedule, schedule, line: line)
        XCTAssertEqual(result.time?.text, time, line: line)
    }

    func testDays() {
        check("להתקשר לרופא", "להתקשר לרופא", nil)
        check("להתקשר לרופא היום", "להתקשר לרופא", .day(today))
        check("מחר להתקשר לרופא", "להתקשר לרופא", .day(today + 1))
        check("להתקשר מחרתיים לרופא", "להתקשר לרופא", .day(today + 2))
        check("לכתוב סיכום השבוע", "לכתוב סיכום", .week(today.weekStart))
        check("לכתוב סיכום בשבוע הבא", "לכתוב סיכום", .week(today.weekStart + 7))
        check("קניות ביום ראשון", "קניות", .day(today + 3))
        check("קניות ביום שישי", "קניות", .day(today + 1))
        check("קניות בשבת", "קניות", .day(today + 2))
        check("קניות ביום חמישי", "קניות", .day(today + 7))
        check("קניות מחר, חלב", "קניות, חלב", .day(today + 1))
    }

    func testWordsInsideOtherWordsAreNotDays() {
        check("לברר מה קרה למחרת", "לברר מה קרה למחרת", nil)
        check("לסכם את היומן", "לסכם את היומן", nil)
    }

    func testTimes() {
        check("להתקשר לרופא מחר ב-10:00", "להתקשר לרופא", .day(today + 1), "10:00")
        check("מחר ב-10 להתקשר לרופא", "להתקשר לרופא", .day(today + 1), "10:00")
        check("להתקשר מחר ב10:30", "להתקשר", .day(today + 1), "10:30")
        check("אימון בשעה 18", "אימון", .day(today), "18:00")
        check("אימון מחר ב-8 בערב", "אימון", .day(today + 1), "20:00")
        check("ב-9:15 ביום ראשון פגישה", "פגישה", .day(today + 3), "09:15")
        // An hour that has passed today means tomorrow.
        check("להתקשר ב-10:00", "להתקשר", .day(today + 1), "10:00")
        check("להתקשר ב-16:00", "להתקשר", .day(today), "16:00")
    }

    func testNumbersThatAreNotTimes() {
        check("לקנות חולצה ב-10 שקלים", "לקנות חולצה ב-10 שקלים", nil)
        check("מחר ב-25:00", "ב-25:00", .day(today + 1))
        check("לקרוא את ה-README עד 10:00", "לקרוא את ה-README עד 10:00", nil)
        // A time needs a day.
        check("השבוע ב-10:00", "ב-10:00", .week(today.weekStart))
    }

    func testMarksTheFoundPartsForColoring() {
        let text = "להתקשר לרופא מחר ב-10:00"
        let result = QuickText(text, today: today, now: ClockTime(hour: 14, minute: 0)!)
        XCTAssertEqual(result.found.map { (text as NSString).substring(with: $0) }, ["מחר", "ב-10:00"])
    }
}
