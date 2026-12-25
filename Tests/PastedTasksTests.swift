import XCTest

final class PastedTasksTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)

    private func lines(_ text: String) -> [PastedTasks.Line] {
        PastedTasks(text, today: today, now: ClockTime(hour: 12, minute: 0)!).lines
    }

    func testOneTaskOnEachLine() {
        XCTAssertEqual(lines("להשקות\n\n   \r\nלקרוא פרק\n").map(\.title), ["להשקות", "לקרוא פרק"])
        XCTAssertEqual(lines(""), [])
    }

    func testMarksOfCopiedLists() {
        let text = "- א\n• ב\n* ג\n1. ד\n12) ה\n- [ ] ו\n☐ ז\n\u{200F}- ח"
        XCTAssertEqual(lines(text).map(\.title), ["א", "ב", "ג", "ד", "ה", "ו", "ז", "ח"])
    }

    func testNumbersInANameStay() {
        XCTAssertEqual(lines("3 ספרים להחזיר\n3.5 קילו תפוחים").map(\.title), ["3 ספרים להחזיר", "3.5 קילו תפוחים"])
    }

    func testDayAndTime() {
        let line = lines("- להזמין שולחן מחר ב-10:00")[0]
        XCTAssertEqual(line.title, "להזמין שולחן")
        XCTAssertEqual(line.schedule, .day(today + 1))
        XCTAssertEqual(line.time, ClockTime(hour: 10, minute: 0))
        XCTAssertEqual(lines("מחר").map(\.title), ["מחר"])
        XCTAssertEqual(lines("לסדר")[0].schedule, .unplanned)
    }

    func testListsAreFoundOrMade() {
        let pasted = PastedTasks("ראשונה\nבית:\nשנייה\nגינה:\nשלישית\nרביעית\nכללי:\nחמישית", today: today, now: ClockTime(hour: 12, minute: 0)!)
        var data = AppData(lists: [TaskList(id: "home", name: "בית", color: 0), TaskList(id: "books", name: "ספרים", color: 1)])
        data.add(pasted, to: "books", at: Date(timeIntervalSinceReferenceDate: 0))
        XCTAssertEqual(data.lists.map(\.name), ["בית", "ספרים", "גינה"])
        XCTAssertEqual(data.lists[2].color, 2)
        let garden = data.lists[2].id
        XCTAssertEqual(data.tasks.map(\.listID), ["books", "home", garden, garden, nil])
        XCTAssertEqual(data.tasks.shuffled().sorted(by: WeekPlan.order).map(\.title), ["ראשונה", "שנייה", "שלישית", "רביעית", "חמישית"])
    }
}
