import XCTest

final class AgentMessageTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)

    func testEverythingAboutTheTaskIsInTheMessage() {
        let task = TaskItem(
            title: "להזמין שולחן", note: " ליד החלון \n", schedule: .day(today), time: ClockTime(hour: 18, minute: 30),
            steps: [Step(title: "לברר שעות", isDone: true), Step(title: "להתקשר")])
        let text = AgentMessage.text(for: task, list: "בית", today: today)
        XCTAssertTrue(text.contains("המשימה: להזמין שולחן\nרשימה: בית\nמועד: יום חמישי, 24 בדצמבר, 18:30\nהתאריך היום: יום חמישי, 24 בדצמבר 2026"))
        XCTAssertTrue(text.contains("פרטים:\nליד החלון\n"))
        XCTAssertTrue(text.contains("- לברר שעות (כבר בוצע)\n- להתקשר\n"))
        XCTAssertTrue(text.contains("\nבית:\n"))
    }

    func testEmptyPartsAreLeftOut() {
        let text = AgentMessage.text(for: TaskItem(title: "לסדר"), list: "כללי", today: today)
        for part in ["מועד:", "פרטים:", "צעדים:"] { XCTAssertFalse(text.contains(part)) }
    }

    /// What the agent copies from the example can be pasted into the app.
    func testTheFormOfTheAnswerIsReadByTheApp() throws {
        let text = AgentMessage.text(for: TaskItem(title: "לסדר"), list: "בית", today: today)
        let answer = text[try XCTUnwrap(text.range(of: "בית:\n", options: .backwards)).lowerBound...]
        let lines = PastedTasks(String(answer), today: today, now: ClockTime(hour: 12, minute: 0)!).lines
        XCTAssertEqual(lines.map(\.title), ["להתקשר ולאשר", "לבחור אחת מההצעות"])
        XCTAssertEqual(lines.map(\.list), ["בית", "בית"])
        XCTAssertEqual(lines.map(\.importance), [4, 3])
        XCTAssertEqual(lines[0].schedule, .day(today + 1))
        XCTAssertEqual(lines[0].time, ClockTime(hour: 10, minute: 0))
    }

    func testManyTasksAreGroupedByList() {
        let data = AppData(tasks: [
            TaskItem(title: "לצבוע", note: "לבן\nמט", listID: "x", steps: [Step(title: "למדוד", isDone: true), Step(title: "לקנות")], importance: 5),
            TaskItem(title: "לקרוא", schedule: .day(today + 1), importance: 2),
            TaskItem(title: "לנקות", listID: "x"),
        ], lists: [TaskList(id: "x", name: "בית", color: 0)])
        let text = AgentMessage.text(for: data.tasks, data: data, today: today)
        XCTAssertTrue(text.contains("בית:\n- לצבוע (חשיבות 5). לבן, מט. צעדים: לקנות\n- לנקות\n\nכללי:\n- לקרוא (מחר, חשיבות 2)\n"))
    }
}
