import XCTest

final class AgentMessageTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)

    func testEverythingAboutTheTaskIsInTheMessage() {
        let task = TaskItem(
            title: "להזמין שולחן", note: " ליד החלון \n", schedule: .day(today), time: ClockTime(hour: 18, minute: 30),
            steps: [Step(title: "לברר שעות", isDone: true), Step(title: "להתקשר")])
        let text = AgentMessage.text(for: task, list: "בית", today: today)
        XCTAssertTrue(text.contains("משימה: להזמין שולחן\nרשימה: בית\nמועד: יום חמישי, 24 בדצמבר, 18:30\n"))
        XCTAssertTrue(text.contains("פרטים:\nליד החלון\n"))
        XCTAssertTrue(text.contains("- לברר שעות (כבר בוצע)\n- להתקשר\n"))
        XCTAssertTrue(text.contains("\"בית:\""))
    }

    func testEmptyPartsAreLeftOut() {
        let text = AgentMessage.text(for: TaskItem(title: "לסדר"), list: "כללי", today: today)
        for part in ["מועד:", "פרטים:", "צעדים:"] { XCTAssertFalse(text.contains(part)) }
    }
}
