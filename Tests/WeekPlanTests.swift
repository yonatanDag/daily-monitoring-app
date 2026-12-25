import XCTest

final class WeekPlanTests: XCTestCase {
    /// Thursday 24 December 2026. Its week starts on Sunday the 20th.
    private let today = Day(year: 2026, month: 12, day: 24)

    private func task(_ title: String, _ schedule: Schedule, _ change: (inout TaskItem) -> Void = { _ in }) -> TaskItem {
        var task = TaskItem(id: title, title: title, schedule: schedule)
        change(&task)
        return task
    }

    private func plan(_ tasks: [TaskItem], week: Day? = nil, today day: Day? = nil, keeping: Set<String> = []) -> WeekPlan {
        WeekPlan(tasks: tasks, week: week ?? (day ?? today), today: day ?? today, keeping: keeping)
    }

    func testOpenTaskFromAnEarlierDayIsShownToday() {
        let plan = plan([task("a", .day(today - 3)), task("b", .day(today - 30))])
        XCTAssertEqual(Set(plan.days[4].open.map(\.id)), ["a", "b"])
        XCTAssertTrue(plan.days[1].open.isEmpty)
    }

    func testWeekTaskMovesToTheNextWeekOnSunday() {
        let loose = [task("a", .week(today.weekStart))]
        let saturday = today + 2
        XCTAssertEqual(plan(loose, today: saturday).loose.count, 1)
        XCTAssertEqual(plan(loose, today: saturday + 1).loose.count, 1)
        // It is no longer in the week it left.
        XCTAssertTrue(plan(loose, week: today, today: saturday + 1).loose.isEmpty)
    }

    func testFutureTasksStayInTheirOwnWeek() {
        let tasks = [task("a", .week(today.weekStart + 7)), task("b", .day(today + 3)), task("c", .unplanned)]
        XCTAssertEqual(plan(tasks).total, 0)
        XCTAssertEqual(plan(tasks, week: today + 7).open.map(\.id), ["b", "a"])
    }

    func testImportantTasksWithoutADateAreInTheCurrentWeekOnly() {
        let tasks = [task("four", .unplanned) { $0.importance = 4 }, task("five", .unplanned) { $0.importance = 5 },
                     task("three", .unplanned) { $0.importance = 3 }, task("none", .unplanned), task("day", .day(today))]
        XCTAssertEqual(plan(tasks).open.map(\.id), ["day", "five", "four"])
        XCTAssertEqual(plan(tasks).total, 3)
        for week in [today - 7, today + 7] { XCTAssertTrue(plan(tasks, week: week).open.isEmpty) }
    }

    func testWeekAcrossNewYear() {
        let friday = Day(year: 2027, month: 1, day: 1)
        let plan = plan([task("a", .day(friday)), task("b", .day(friday - 1))], today: friday - 1)
        XCTAssertEqual(plan.start.iso, "2026-12-27")
        XCTAssertEqual(plan.open.map(\.id), ["b", "a"])
    }

    func testRingIsTheShareOfTheDaysTasksThatAreDone() {
        let done = task("a", .day(today)) { $0.isDone = true; $0.doneOn = self.today }
        let plan = plan([done, task("b", .day(today)), task("c", .day(today))])
        XCTAssertEqual(plan.days[4].share, 1.0 / 3, accuracy: 0.001)
        XCTAssertEqual(plan.left, 2)
        XCTAssertEqual(plan.total, 3)
    }

    func testDoneEarlyCountsOnItsDayAndDoneLateOnTheDayItWasDone() {
        let early = task("a", .day(today + 1)) { $0.isDone = true; $0.doneOn = self.today }
        let late = task("b", .day(today - 3)) { $0.isDone = true; $0.doneOn = self.today }
        let plan = plan([early, late])
        XCTAssertEqual(plan.days.map(\.doneCount), [0, 0, 0, 0, 1, 1, 0])
    }

    func testOrderIsDayThenTimeThenAge() {
        let tasks = [
            task("week", .week(today.weekStart)),
            task("noTime", .day(today)),
            task("evening", .day(today)) { $0.time = ClockTime(hour: 20, minute: 30) },
            task("tomorrow", .day(today + 1)),
            task("afternoon", .day(today)) { $0.time = ClockTime(hour: 18, minute: 0) },
        ]
        XCTAssertEqual(plan(tasks).open.map(\.id), ["afternoon", "evening", "noTime", "tomorrow", "week"])
    }

    func testTickedTaskStaysInPlaceButIsNotCountedTwice() {
        let done = task("a", .day(today)) { $0.isDone = true; $0.doneOn = self.today }
        let plan = plan([done], keeping: ["a"])
        XCTAssertEqual(plan.days[4].open.count, 1)
        XCTAssertEqual(plan.left, 0)
        XCTAssertEqual(plan.total, 1)
        XCTAssertEqual(plan.days[4].share, 1)
    }

    func testRepeatingTaskIsBothDoneAndOpenInTheSameWeek() {
        let daily = task("a", .day(today + 1)) { $0.repeats = .daily; $0.log = [self.today - 1, self.today] }
        let plan = plan([daily])
        XCTAssertEqual(plan.done.count, 2)
        XCTAssertEqual(plan.left, 1)
    }
}
