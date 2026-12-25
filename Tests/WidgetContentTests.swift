import XCTest

final class WidgetContentTests: XCTestCase {
    /// Thursday 24 December 2026.
    private let today = Day(year: 2026, month: 12, day: 24)

    private var data: AppData {
        AppData(tasks: [
            TaskItem(id: "week", title: "week", listID: "x", schedule: .week(today.weekStart)),
            TaskItem(id: "today", title: "today", listID: "y", schedule: .day(today)),
            TaskItem(id: "late", title: "late", schedule: .day(today - 2)),
            TaskItem(id: "someday", title: "someday", listID: "x"),
            TaskItem(id: "done", title: "done", listID: "x", schedule: .day(today), isDone: true, doneOn: today),
        ], lists: [TaskList(id: "x", name: "x", color: 0), TaskList(id: "y", name: "y", color: 1)])
    }

    private func ids(_ content: WidgetContent) -> [String] { content.tasks.map(\.id) }

    func testAutomaticIsTheWeekAndThenTasksWithoutADay() {
        let content = WidgetContent(data: data, today: today)
        XCTAssertEqual(ids(content), ["late", "today", "week", "someday"])
        XCTAssertEqual(content.left, 4)
        XCTAssertEqual(content.total, 5)
        XCTAssertEqual(content.title, "המשימות שלי")
        var planned = data
        planned.tasks.removeAll { $0.id == "someday" }
        XCTAssertEqual(WidgetContent(data: planned, today: today).title, "השבוע")
    }

    func testToday() {
        let content = WidgetContent(data: data, today: today, show: .today)
        XCTAssertEqual(ids(content), ["late", "today"])
        XCTAssertEqual(content.doneCount, 1)
    }

    func testListAndOrder() {
        XCTAssertEqual(ids(WidgetContent(data: data, today: today, lists: .only("x"))), ["week", "someday"])
        XCTAssertEqual(ids(WidgetContent(data: data, today: today, lists: .only(nil))), ["late"])
        XCTAssertEqual(ids(WidgetContent(data: data, today: today, order: .byList)), ["week", "someday", "today", "late"])
    }

    func testDoneTaskLeavesAndTheNextChosenOneMovesUp() {
        var data = data
        data.setInWidget("someday", true)
        data.setInWidget("today", true)
        XCTAssertEqual(ids(WidgetContent(data: data, today: today, show: .chosen)), ["today", "someday"])
        data.finish("today", today: today)
        let content = WidgetContent(data: data, today: today, show: .chosen)
        XCTAssertEqual(ids(content), ["someday"])
        XCTAssertEqual(content.doneCount, 1)
    }

    func testAutomaticFollowsTheSettingInTheApp() {
        var data = data
        data.setInWidget("week", true)
        XCTAssertEqual(WidgetContent(data: data, today: today).left, 4)
        data.widgetMode = .chosen
        XCTAssertEqual(ids(WidgetContent(data: data, today: today)), ["week"])
        XCTAssertEqual(ids(WidgetContent(data: data, today: today, show: .today)), ["late", "today"])
    }

    func testNewlyChosenTaskGoesLast() {
        var data = data
        data.setInWidget("week", true)
        data.setInWidget("today", true)
        data.setInWidget("week", true)
        XCTAssertEqual(data.task("week")?.widgetOrder, 0)
        XCTAssertEqual(data.task("today")?.widgetOrder, 1)
        data.setInWidget("week", false)
        XCTAssertNil(data.task("week")?.widgetOrder)
    }

    func testReadsAFileFromMilestone1() throws {
        let old = #"{"version":1,"lists":[],"tasks":[{"id":"a","title":"a","note":"","schedule":"","steps":[],"isDone":false,"log":[],"createdAt":0}]}"#
        let data = try JSONDecoder().decode(AppData.self, from: Data(old.utf8))
        XCTAssertNil(data.tasks[0].widgetOrder)
        XCTAssertNil(data.widgetMode)
    }
}
