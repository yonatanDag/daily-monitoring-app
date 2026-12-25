import XCTest

final class ListOrderTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)

    private var data: AppData {
        AppData(tasks: [
            TaskItem(id: "soon", title: "לקנות זרעים", listID: "x", schedule: .day(today + 1), importance: 1),
            TaskItem(id: "later", title: "לגזום", note: "עם מזמרה", listID: "x", schedule: .day(today + 5), importance: 5),
            TaskItem(id: "never", title: "לצבוע", listID: "x", steps: [Step(title: "לבחור גוון")], importance: 3),
            TaskItem(id: "other", title: "לקנות ספר", importance: 4),
        ], lists: [TaskList(id: "x", name: "גינה", color: 0)])
    }

    private func ids(_ data: AppData, _ order: ListOrder) -> [String] {
        data.openTasks(in: .only("x"), order: order, today: today).map(\.id)
    }

    func testOrders() {
        var data = data
        XCTAssertEqual(ids(data, .byDate), ["soon", "later", "never"])
        XCTAssertEqual(ids(data, .byImportance), ["later", "never", "soon"])
        // Nothing was placed yet, so it starts by date.
        XCTAssertEqual(ids(data, .mine), ["soon", "later", "never"])
        data.arrange(["never", "soon", "later"])
        XCTAssertEqual(ids(data, .mine), ["never", "soon", "later"])
        data.tasks.append(TaskItem(id: "new", title: "new", listID: "x", schedule: .day(today)))
        XCTAssertEqual(ids(data, .mine), ["never", "soon", "later", "new"])
    }

    func testOneOrderForAllLists() {
        var data = data
        func all() -> [String] { data.openTasks(in: .all, order: .mine, today: today).map(\.id) }
        XCTAssertEqual(all(), ["soon", "later", "other", "never"])
        // Sorting one list leaves the tasks of the others in their places.
        data.arrange(["never", "soon", "later"])
        XCTAssertEqual(all(), ["never", "soon", "other", "later"])
        data.arrange(["later", "other", "never", "soon"])
        XCTAssertEqual(all(), ["later", "other", "never", "soon"])
        XCTAssertEqual(ids(data, .mine), ["later", "never", "soon"])
    }

    func testAllListsByImportance() {
        XCTAssertEqual(data.openTasks(in: .all, order: .byImportance, today: today).map(\.id), ["later", "other", "never", "soon"])
        XCTAssertEqual(data.openTasks(in: .only(nil), order: .byDate, today: today).map(\.id), ["other"])
    }

    func testSearch() {
        func found(_ text: String) -> [String] { data.search(text).map(\.id) }
        XCTAssertEqual(found("לקנות"), ["soon", "other"])
        XCTAssertEqual(found("לקנות גינה"), ["soon"])
        XCTAssertEqual(found("מזמרה"), ["later"])
        XCTAssertEqual(found("גוון"), ["never"])
        XCTAssertEqual(found("  "), [])
    }

    func testBackupIsDueAfterAWeek() {
        func isDue(_ last: String, snoozed: String = "") -> Bool { BackupReminder.isDue(last: last, snoozed: snoozed, today: today) }
        XCTAssertTrue(isDue(""))
        XCTAssertFalse(isDue((today - 6).iso))
        XCTAssertTrue(isDue((today - 7).iso))
        XCTAssertFalse(isDue("", snoozed: today.iso))
        XCTAssertTrue(isDue("", snoozed: (today - 1).iso))
    }
}
