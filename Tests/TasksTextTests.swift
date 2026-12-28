import XCTest

final class TasksTextTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)

    func testEveryDetailIsInTheText() {
        let data = AppData(tasks: [
            TaskItem(title: "לקרוא"),
            TaskItem(
                title: "להזמין שולחן", note: " ליד החלון \n", listID: "x", schedule: .day(today), time: ClockTime(hour: 18, minute: 30),
                repeats: .weekly, steps: [Step(title: "לברר שעות", isDone: true), Step(title: "להתקשר")], importance: 4),
            TaskItem(title: "לצבוע", note: "לבן\n\nמט", listID: "x"),
        ], lists: [TaskList(id: "empty", name: "גינה", color: 1), TaskList(id: "x", name: "בית", color: 0)])
        XCTAssertEqual(TasksText.text(data, today: today), """
            המשימות שלי, נכון ליום חמישי, 24 בדצמבר 2026
            3 משימות פתוחות

            רשימה: כללי (1)

            1. לקרוא

            רשימה: בית (2)

            2. להזמין שולחן
               מועד: יום חמישי, 24 בדצמבר, 18:30
               חזרה: כל שבוע
               חשיבות: 4 מתוך 5
               פירוט: ליד החלון
               צעדים:
               - לברר שעות (כבר בוצע)
               - להתקשר

            3. לצבוע
               פירוט:
               לבן
               מט
            """)
    }

    func testOnlyOpenTasksAndNoneIsLeftOut() {
        let data = AppData(tasks: [
            TaskItem(title: "לנקות", isDone: true, doneOn: today),
            TaskItem(title: "לסדר", listID: "missing"),
        ])
        let text = TasksText.text(data, today: today)
        XCTAssertFalse(text.contains("לנקות"))
        XCTAssertTrue(text.contains("משימה פתוחה אחת\n\nרשימה: כללי (1)\n\n1. לסדר"))
    }

    func testAnotherYearIsWritten() {
        let data = AppData(tasks: [TaskItem(title: "לחדש", schedule: .day(Day(year: 2027, month: 2, day: 1)))])
        XCTAssertTrue(TasksText.text(data, today: today).contains("1 בפברואר (2027)"))
    }
}
