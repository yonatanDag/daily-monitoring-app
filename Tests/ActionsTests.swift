import XCTest

final class ActionsTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)

    private func data(_ schedule: Schedule, repeats: RepeatRule? = nil) -> AppData {
        AppData(tasks: [TaskItem(id: "a", title: "a", schedule: schedule, repeats: repeats,
                                 steps: [Step(title: "s", isDone: true)])])
    }

    func testFinishAndReopen() {
        var data = data(.day(today))
        XCTAssertTrue(data.finish("a", today: today))
        XCTAssertTrue(data.tasks[0].isDone)
        XCTAssertEqual(data.tasks[0].doneOn, today)
        XCTAssertFalse(data.finish("a", today: today))
        data.reopen("a", today: today)
        XCTAssertFalse(data.tasks[0].isDone)
        XCTAssertNil(data.tasks[0].doneOn)
    }

    func testDailyTaskMovesToTheNextDay() {
        var data = data(.day(today), repeats: .daily)
        data.finish("a", today: today)
        XCTAssertFalse(data.tasks[0].isDone)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 1))
        XCTAssertEqual(data.tasks[0].log, [today])
        XCTAssertFalse(data.tasks[0].steps[0].isDone)
    }

    func testDailyTaskDoneEarlyDoesNotRepeatTheSameDay() {
        var data = data(.day(today + 1), repeats: .daily)
        data.finish("a", today: today)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 2))
    }

    func testLateWeeklyTaskKeepsItsWeekday() {
        var data = data(.day(today - 16), repeats: .weekly)
        data.finish("a", today: today)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 5))
        // It counts for its own day, and the one of a week before is only a passed day.
        XCTAssertEqual(data.tasks[0].log, [today - 2])
    }

    func testWeeklyTaskMovedOnceReturnsToItsWeekday() {
        var data = data(.day(today), repeats: .weekly)
        data.moveToTomorrow("a", today: today)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 1))
        // Moved again the next day.
        data.moveToTomorrow("a", today: today + 1)
        data.finish("a", today: today + 2)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 7))
        data.finish("a", today: today + 7)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 14))
    }

    func testDailyTaskMovedOnceDoesNotRepeatTheSameDay() {
        var data = data(.day(today), repeats: .daily)
        data.moveToTomorrow("a", today: today)
        data.finish("a", today: today + 1)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 2))
    }

    func testOutdatedWidgetTapDoesNotFinishTheNextDate() {
        var data = data(.day(today), repeats: .daily)
        XCTAssertTrue(data.finish("a", today: today, expected: .day(today)))
        XCTAssertFalse(data.finish("a", today: today, expected: .day(today)))
        XCTAssertEqual(data.tasks[0].log.count, 1)
    }

    func testReopeningOneDateOfARepeatingTask() {
        var data = data(.day(today), repeats: .daily)
        data.finish("a", today: today)
        data.reopen("a", occurrence: today, today: today)
        XCTAssertEqual(data.tasks[0].schedule, .day(today))
        XCTAssertTrue(data.tasks[0].log.isEmpty)
    }

    func testMovingOffADayDropsTimeAndRepeat() {
        var data = data(.day(today), repeats: .weekly)
        data.tasks[0].time = ClockTime(hour: 9, minute: 0)
        data.reschedule("a", to: .day(today + 1))
        XCTAssertNotNil(data.tasks[0].time)
        data.reschedule("a", to: .week(today.weekStart))
        XCTAssertNil(data.tasks[0].time)
        XCTAssertNil(data.tasks[0].repeats)
    }

    func testDeletingAListKeepsItsTasks() {
        var data = AppData(tasks: [TaskItem(title: "a", listID: "x")], lists: [TaskList(id: "x", name: "x", color: 0)])
        XCTAssertEqual(data.nextColor, 1)
        data.deleteList("x")
        XCTAssertTrue(data.lists.isEmpty)
        XCTAssertEqual(data.tasks.count, 1)
        XCTAssertNil(data.tasks[0].listID)
    }

    func testReopeningAWeeklyTaskThatWasDoneLateKeepsItsWeekday() {
        // Belongs to Sunday, done on Tuesday.
        let sunday = today.weekStart
        var data = data(.day(sunday), repeats: .weekly)
        data.finish("a", today: sunday + 2)
        XCTAssertEqual(data.tasks[0].schedule, .day(sunday + 7))
        XCTAssertEqual(data.tasks[0].log, [sunday])
        data.reopen("a", occurrence: sunday, today: sunday + 2)
        XCTAssertEqual(data.tasks[0].schedule, .day(sunday))
        data.finish("a", today: sunday + 2)
        XCTAssertEqual(data.tasks[0].schedule, .day(sunday + 7))
    }

    func testReopeningAnOldDateOfATaskThatIsDoneOpensIt() {
        var data = data(.day(today), repeats: .daily)
        data.finish("a", today: today)
        data.tasks[0].repeats = nil
        data.finish("a", today: today + 1)
        data.reopen("a", occurrence: today, today: today + 1)
        XCTAssertFalse(data.tasks[0].isDone)
        XCTAssertEqual(data.tasks[0].schedule, .day(today))
    }
}
