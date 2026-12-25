import XCTest

final class ImportanceTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)

    private func task(_ importance: Int?, _ schedule: Schedule = .unplanned, id: String = "a") -> TaskItem {
        TaskItem(id: id, title: id, schedule: schedule, createdAt: Date(timeIntervalSinceReferenceDate: 0), importance: importance)
    }

    func testRisesAsTheDayComesNear() {
        let values = [10, 3, 2, 1, 0, -4].map { task(2, .day(today + $0)).importance(on: today) }
        XCTAssertEqual(values, [2, 2, 3, 3, 4, 4])
        XCTAssertEqual(task(5, .day(today)).importance(on: today), 5)
    }

    func testWithoutADayOrAChoice() {
        XCTAssertEqual(task(2).importance(on: today), 2)
        XCTAssertEqual(task(2, .week(today.weekStart)).importance(on: today), 2)
        XCTAssertEqual(task(nil).importance(on: today), 3)
    }

    func testWidgetOrder() {
        let week = Schedule.week(today.weekStart)
        let data = AppData(tasks: [
            task(1, .day(today), id: "todayLow"), task(nil, week, id: "regular"), task(5, week, id: "top"),
            task(3, .day(today + 1), id: "tomorrow"), task(5, id: "topWithoutADay"), task(1, id: "lowWithoutADay"),
        ])
        let content = WidgetContent(data: data, today: today, order: .byImportance)
        XCTAssertEqual(content.tasks.map(\.id), ["top", "topWithoutADay", "tomorrow", "todayLow", "regular", "lowWithoutADay"])
    }

    func testOnTheSameDayTimesComeFirstAndThenImportance() {
        var timed = task(1, .day(today), id: "timed")
        timed.time = ClockTime(hour: 9, minute: 0)
        let plan = WeekPlan(tasks: [task(2, .day(today), id: "low"), task(5, .day(today), id: "high"), timed], week: today, today: today)
        XCTAssertEqual(plan.open.map(\.id), ["timed", "high", "low"])
    }

    func testReadFromText() {
        let now = ClockTime(hour: 12, minute: 0)!
        let found = QuickText("להתקשר לרופא מחר ב-10:00 חשיבות 4", today: today, now: now)
        XCTAssertEqual(found.title, "להתקשר לרופא")
        XCTAssertEqual(found.importance, 4)
        XCTAssertEqual(found.schedule, .day(today + 1))
        XCTAssertEqual(QuickText("לסדר, חשיבות: 5", today: today, now: now).title, "לסדר")
        for text in ["חשיבות 7", "חשיבות 10", "לכתוב על חשיבות השינה"] {
            let result = QuickText(text, today: today, now: now)
            XCTAssertNil(result.importance)
            XCTAssertEqual(result.title, text)
        }
    }

    func testPastedLinesWithoutAnImportanceGetTheChosenOne() {
        var data = AppData(tasks: [task(2, id: "לסדר")])
        let pasted = PastedTasks("לסדר\nלצבוע\nלנקות חשיבות 5", today: today, now: ClockTime(hour: 12, minute: 0)!)
        data.add(pasted, to: nil, importance: 3)
        XCTAssertEqual(data.tasks.map(\.importance), [2, 3, 5])
    }

    func testPastingAKnownTaskUpdatesIt() {
        var data = AppData(tasks: [task(nil, .day(today + 5), id: "לסדר")], lists: [TaskList(id: "home", name: "בית", color: 0)])
        let now = ClockTime(hour: 12, minute: 0)!
        data.add(PastedTasks("לסדר חשיבות 4\nבית:\nלסדר חשיבות 2", today: today, now: now), to: nil)
        XCTAssertEqual(data.tasks.map(\.importance), [4, 2])
        XCTAssertEqual(data.tasks.map(\.listID), [nil, "home"])
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 5))
    }
}
