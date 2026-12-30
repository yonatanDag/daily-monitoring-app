import XCTest

/// Ticking a repeating task for a day that passed.
final class PassedDaysTests: XCTestCase {
    /// Thursday 24 December 2026.
    private let today = Day(year: 2026, month: 12, day: 24)

    private func data(_ day: Day, _ rule: RepeatRule = .daily, _ change: (inout TaskItem) -> Void = { _ in }) -> AppData {
        var task = TaskItem(id: "a", title: "a", schedule: .day(day), repeats: rule, importance: 3)
        change(&task)
        return AppData(tasks: [task])
    }

    private func plan(_ data: AppData, week: Day? = nil, today day: Day? = nil) -> WeekPlan {
        WeekPlan(tasks: data.tasks, week: week ?? day ?? today, today: day ?? today)
    }

    func testAfterMidnightYesterdayShowsBesideToday() {
        let data = data(today - 1)
        let plan = plan(data)
        XCTAssertEqual(plan.fromYesterday.map(\.id), ["a"])
        XCTAssertEqual(plan.days[4].open.map(\.schedule), [.day(today)])
        XCTAssertEqual(plan.days[4].total, 1)
        XCTAssertEqual(plan.left, 1)
        XCTAssertEqual(plan.days[3].missed.count, 1)
        // The next midnight takes it away from today, and it stays on its own day.
        let next = self.plan(data, today: today + 1)
        XCTAssertEqual(next.days.map(\.missed.count), [0, 0, 0, 1, 1, 0, 0])
        XCTAssertEqual(next.fromYesterday.count, 1)
        XCTAssertTrue(self.plan(data, week: today + 7).fromYesterday.isEmpty)
    }

    func testYesterdayInTheWeekBefore() {
        let sunday = today.weekStart
        let data = data(sunday - 1)
        XCTAssertEqual(plan(data, today: sunday).fromYesterday.count, 1)
        XCTAssertEqual(plan(data, week: sunday - 7, today: sunday).days[6].missed.count, 1)
        XCTAssertTrue(plan(data, week: sunday - 7, today: sunday).fromYesterday.isEmpty)
    }

    func testTickingYesterdayLeavesTodayAndTheNextDate() {
        var data = data(today - 1)
        data.roll(to: today)
        XCTAssertTrue(data.finish("a", today: today, expected: .day(today - 1)))
        XCTAssertEqual(data.tasks[0].schedule, .day(today))
        XCTAssertEqual(data.tasks[0].log, [today - 1])
        XCTAssertNil(data.tasks[0].missed)
        XCTAssertTrue(plan(data).fromYesterday.isEmpty)
        XCTAssertFalse(data.finish("a", today: today, expected: .day(today - 1)))

        data.finish("a", today: today)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 1))
        XCTAssertEqual(data.tasks[0].log, [today - 1, today])
    }

    func testTickingTodayFirstKeepsYesterday() {
        var data = data(today - 1)
        data.finish("a", today: today)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 1))
        XCTAssertEqual(data.tasks[0].log, [today])
        XCTAssertEqual(plan(data).fromYesterday.count, 1)
        data.finish("a", today: today, expected: .day(today - 1))
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 1))
        XCTAssertEqual(data.tasks[0].log, [today - 1, today])
    }

    func testAnOutdatedWidgetTicksTheDayItShowed() {
        // Drawn before midnight and tapped after it.
        var data = data(today - 1)
        XCTAssertTrue(data.finish("a", today: today, expected: .day(today - 1)))
        XCTAssertEqual(data.tasks[0].schedule, .day(today))
        // Drawn again, it shows today.
        XCTAssertEqual(WidgetContent(data: self.data(today - 1), today: today).tasks.map(\.schedule), [.day(today)])
    }

    func testUndoingAPassedDayChangesOnlyThatDay() {
        var data = data(today - 2)
        for day in [today - 2, today - 1, today] { data.finish("a", today: day) }
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 1))
        data.reopen("a", occurrence: today - 1, today: today)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 1))
        XCTAssertEqual(data.tasks[0].log, [today - 2, today])
        XCTAssertEqual(data.tasks[0].missedDays(on: today), [today - 1])
        // Undoing today opens today, and a tick returns to the same next date.
        data.reopen("a", occurrence: today, today: today)
        XCTAssertEqual(data.tasks[0].schedule, .day(today))
        XCTAssertEqual(data.tasks[0].missedDays(on: today), [today - 1])
        data.finish("a", today: today)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 1))
    }

    func testOnlyAWeekBack() {
        var data = data(today - 30)
        data.roll(to: today)
        XCTAssertEqual(data.tasks[0].missedDays(on: today), (1...7).reversed().map { today - $0 })
        XCTAssertFalse(data.finish("a", today: today, expected: .day(today - 8)))
        data.roll(to: today + 1)
        XCTAssertEqual(data.tasks[0].missed?.first, today - 6)
        let once = data
        data.roll(to: today + 1)
        XCTAssertEqual(data, once)
    }

    func testAWeeklyTaskStaysInTodayUntilItsNextDate() {
        let monday = today - 3
        var data = data(monday, .weekly)
        XCTAssertEqual(plan(data).days[4].open.map(\.schedule), [.day(monday)])
        XCTAssertTrue(plan(data).fromYesterday.isEmpty)
        XCTAssertEqual(plan(data).days[1].missed.count, 0)
        var late = data
        late.finish("a", today: today)
        XCTAssertEqual(late.tasks[0].log, [monday])
        XCTAssertEqual(late.tasks[0].schedule, .day(monday + 7))

        data.roll(to: monday + 7)
        XCTAssertEqual(data.tasks[0].schedule, .day(monday + 7))
        XCTAssertEqual(data.tasks[0].missedDays(on: monday + 7), [monday])
    }

    func testOtherTasksDoNotRoll() {
        var once = data(today - 3)
        once.tasks[0].repeats = nil
        var waiting = data(today - 3) { $0.waiting = Waiting(since: self.today - 3) }
        var week = AppData(tasks: [TaskItem(id: "a", title: "a", schedule: .week(today - 14))])
        for data in [once, waiting, week, AppData()] { XCTAssertEqual(data.rolled(to: today), data) }
        once.finish("a", today: today)
        XCTAssertEqual(once.tasks[0].doneOn, today)
        waiting.finish("a", today: today)
        XCTAssertEqual(waiting.tasks[0].schedule, .day(today + 1))
        XCTAssertNil(waiting.tasks[0].waiting)
        week.finish("a", today: today)
        XCTAssertTrue(week.tasks[0].isDone)
    }

    func testStepsOfYesterdayOpenWithItsTick() {
        var data = data(today - 1) {
            $0.steps = [Step(id: "1", title: "1", isDone: true), Step(id: "2", title: "2")]
        }
        data.roll(to: today)
        XCTAssertTrue(data.tasks[0].steps[0].isDone)
        // This one was ticked for today.
        data.tasks[0].steps[1].isDone = true
        data.finish("a", today: today, expected: .day(today - 1))
        XCTAssertEqual(data.tasks[0].steps.map(\.isDone), [false, true])
    }

    func testMovedToTomorrowIsNotAPassedDay() {
        var data = data(today)
        data.moveToTomorrow("a", today: today)
        data.roll(to: today + 1)
        XCTAssertNil(data.tasks[0].missed)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 1))
        data.roll(to: today + 2)
        XCTAssertEqual(data.tasks[0].missed, [today + 1])
    }

    func testAReminderOfYesterdayStaysForItsDay() {
        var data = data(today - 1) { $0.time = ClockTime(hour: 22, minute: 0) }
        data.roll(to: today)
        let id = "a|\((today - 1).iso)"
        XCTAssertEqual(Reminders.day(id), today - 1)
        XCTAssertFalse(Reminders.isOver(id, data, today: today))
        XCTAssertTrue(Reminders.isOver(id, data.rolled(to: today + 1), today: today + 1))
        data.finish("a", today: today, expected: .day(today - 1))
        XCTAssertTrue(Reminders.isOver(id, data, today: today))
        XCTAssertFalse(Reminders.isOver("a|\(today.iso)", data, today: today))
    }

    /// A file of build 29 opens with everything it had, and what is saved now can be read again.
    func testAnOlderFileKeepsEverything() throws {
        let old = Data(#"""
            {"version":1,"lists":[{"id":"l","name":"בית","color":0}],"tasks":[
             {"id":"a","title":"יומית","note":"n","listID":"l","schedule":"2026-12-23","time":"22:00","repeats":"daily","steps":[],
              "isDone":false,"log":["2026-12-21","2026-12-22"],"createdAt":0,"importance":3},
             {"id":"b","title":"רגילה","note":"","schedule":"","steps":[],"isDone":false,"log":[],"createdAt":0}]}
            """#.utf8)
        var data = try TaskStore.decode(old)
        let before = data
        data.roll(to: today)
        XCTAssertEqual(data.tasks[1], before.tasks[1])
        XCTAssertEqual(data.lists, before.lists)
        XCTAssertEqual(data.tasks[0].log, before.tasks[0].log)
        XCTAssertEqual(data.tasks[0].missed, [today - 1])
        XCTAssertEqual(data.tasks[0].time, before.tasks[0].time)
        XCTAssertEqual(try TaskStore.decode(TaskStore.encode(data)), data)
        XCTAssertEqual(data.version, 1)
    }
}
