import XCTest

final class RemindersTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)
    private let noon = ClockTime(hour: 12, minute: 0)!
    private let evening = ClockTime(hour: 18, minute: 30)!
    private let morning = ClockTime(hour: 9, minute: 0)!

    private func task(_ schedule: Schedule, _ time: ClockTime?, repeats: RepeatRule? = nil, id: String = "a") -> TaskItem {
        TaskItem(id: id, title: "t", schedule: schedule, time: time, repeats: repeats)
    }

    private func days(_ data: AppData) -> [Day] {
        Reminders.plan(data, today: today, now: noon).map(\.day)
    }

    func testOnlyTimesThatAreStillAhead() {
        XCTAssertEqual(days(AppData(tasks: [task(.day(today), evening)])), [today])
        XCTAssertEqual(days(AppData(tasks: [task(.day(today), morning)])), [])
        XCTAssertEqual(days(AppData(tasks: [task(.day(today), noon)])), [])
        XCTAssertEqual(days(AppData(tasks: [task(.day(today + 1), morning)])), [today + 1])
        XCTAssertEqual(days(AppData(tasks: [task(.day(today - 1), evening)])), [])
    }

    func testDoneTaskIsQuiet() {
        var data = AppData(tasks: [task(.day(today), evening)])
        data.finish("a", today: today)
        XCTAssertEqual(days(data), [])
        data.reopen("a", today: today)
        XCTAssertEqual(days(data), [today])
    }

    func testNoTimeNeedsTheRegularTime() {
        var data = AppData(tasks: [task(.day(today + 1), nil), task(.week(today.weekStart), nil, id: "b"), task(.unplanned, nil, id: "c")])
        XCTAssertEqual(days(data), [])
        data.regularTime = morning
        let plan = Reminders.plan(data, today: today, now: noon)
        XCTAssertEqual(plan.map(\.taskID), ["a"])
        XCTAssertEqual(plan.map(\.time), [morning])
    }

    func testTurnedOff() {
        var data = AppData(tasks: [task(.day(today), evening)])
        data.remindersOff = true
        XCTAssertEqual(days(data), [])
    }

    func testDailyTaskNotifiesAlsoAfterAMissedDay() {
        let found = days(AppData(tasks: [task(.day(today - 3), evening, repeats: .daily)]))
        XCTAssertEqual(Array(found.prefix(3)), [today, today + 1, today + 2])
    }

    func testDailyTaskDoneTodayStartsTomorrow() {
        var data = AppData(tasks: [task(.day(today), evening, repeats: .daily)])
        data.finish("a", today: today)
        XCTAssertEqual(days(data).first, today + 1)
    }

    func testMovedWeeklyTaskReturnsToItsWeekday() {
        var data = AppData(tasks: [task(.day(today), evening, repeats: .weekly)])
        data.moveToTomorrow("a", today: today)
        XCTAssertEqual(Array(days(data).prefix(3)), [today + 1, today + 7, today + 14])
    }

    func testTheNearestOnesFitIntoTheLimit() {
        let tasks = (1...100).reversed().map { task(.day(today + $0), morning, id: "\($0)") }
        let found = days(AppData(tasks: tasks))
        XCTAssertEqual(found.count, Reminders.limit)
        XCTAssertEqual(found.first, today + 1)
        XCTAssertEqual(found.last, today + Reminders.limit)
    }

    func testShownNotificationLeavesWithItsTask() {
        var data = AppData(tasks: [task(.day(today), evening)])
        let id = "a|\(today.iso)"
        XCTAssertFalse(Reminders.isOver(id, data))
        data.moveToTomorrow("a", today: today)
        XCTAssertTrue(Reminders.isOver(id, data))
        XCTAssertTrue(Reminders.isOver(id, AppData()))
        XCTAssertFalse(Reminders.isOver("something else", data))
    }

    func testTriggerIsAGregorianLocalTime() {
        let parts = Reminders.trigger(Reminder(taskID: "a", title: "t", list: "", day: today, time: evening))
        XCTAssertEqual([parts.year, parts.month, parts.day, parts.hour, parts.minute], [2026, 12, 24, 18, 30])
        XCTAssertEqual(parts.calendar?.identifier, .gregorian)
        XCTAssertNil(parts.timeZone)
    }

    func testOldFilesStillOpen() throws {
        let old = Data(#"{"version":1,"tasks":[],"lists":[]}"#.utf8)
        let data = try JSONDecoder().decode(AppData.self, from: old)
        XCTAssertNil(data.remindersOff)
        XCTAssertNil(data.regularTime)
    }

    func testAReminderThatWasPutOffEndsWithItsTask() {
        var data = AppData(tasks: [task(.day(today), evening)])
        let id = "a|\(today.iso)|again"
        XCTAssertEqual(Reminders.taskID(id), "a")
        XCTAssertFalse(Reminders.isOver(id, data))
        data.finish("a", today: today)
        XCTAssertTrue(Reminders.isOver(id, data))
    }
}
