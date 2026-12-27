import XCTest

/// All tasks and names here are invented.
final class WaitingTests: XCTestCase {
    /// Thursday 24 December 2026.
    private let today = Day(year: 2026, month: 12, day: 24)
    private let nine = ClockTime(hour: 9, minute: 0)!
    private let noon = ClockTime(hour: 12, minute: 0)!

    private func task(
        _ id: String, _ schedule: Schedule = .unplanned, time: ClockTime? = nil, repeats: RepeatRule? = nil, waiting: Waiting? = nil
    ) -> TaskItem {
        TaskItem(id: id, title: id, schedule: schedule, time: time, repeats: repeats,
                 createdAt: Date(timeIntervalSinceReferenceDate: 0), importance: 5, waiting: waiting)
    }

    private func notices(_ data: AppData, now: ClockTime? = nil) -> [WaitingNotice] {
        WaitingNotice.plan(data, today: today, now: now ?? nine)
    }

    // MARK: Saved data

    func testOldFilesStillOpen() throws {
        let old = #"{"version":1,"lists":[],"tasks":[{"id":"a","title":"a","note":"","schedule":"2026-12-24","steps":[],"isDone":false,"log":[],"createdAt":0}]}"#
        let data = try TaskStore.decode(Data(old.utf8))
        XCTAssertNil(data.tasks[0].waiting)
        XCTAssertNil(data.waitingReminderOff)
        XCTAssertEqual(data.waitingLimit, 7)
        XCTAssertEqual(WeekPlan(tasks: data.tasks, week: today, today: today).left, 1)
    }

    /// Nothing new is written for tasks that do not wait, and the version stays, so an older app opens the file too.
    func testTheFileStaysAsItWas() throws {
        let content = try TaskStore.encode(AppData(tasks: [task("a")]))
        XCTAssertFalse(String(decoding: content, as: UTF8.self).contains("waiting"))
        XCTAssertEqual(AppData.currentVersion, 1)
    }

    func testBackupKeepsEverything() throws {
        var data = AppData(tasks: [task("a", waiting: Waiting(from: "הקבלן", since: today - 9, askedAgain: today - 2, checkOn: today + 3))])
        (data.waitingReminderOff, data.waitingTime, data.waitingDays) = (true, noon, 10)
        XCTAssertEqual(try TaskStore.decode(TaskStore.encode(data)), data)
    }

    // MARK: Where it shows

    func testLeavesTheDaysTheListsAndTheCounts() {
        let away = Waiting(since: today)
        let data = AppData(tasks: [
            task("open", .day(today)), task("day", .day(today), waiting: away), task("late", .day(today - 2), waiting: away),
            task("week", .week(today.weekStart), waiting: away), task("none", waiting: away),
        ])
        let plan = WeekPlan(tasks: data.tasks, week: today, today: today)
        XCTAssertEqual(plan.open.map(\.id), ["open"])
        XCTAssertEqual(plan.total, 1)
        XCTAssertEqual(plan.days[4].total, 1)
        XCTAssertEqual(data.openTasks(in: .all, order: .byDate, today: today).map(\.id), ["open"])
        XCTAssertEqual(data.openTasks(in: .all, order: .byDate, today: today, withWaiting: true).count, 5)
        XCTAssertEqual(data.waitingTasks(today: today).count, 4)
    }

    func testTheWidgetsOnlyCountIt() {
        var data = AppData(tasks: [task("open", .day(today)), task("a", .day(today), waiting: Waiting(since: today)), task("b", waiting: Waiting(since: today))])
        for id in ["open", "a"] { data.setInWidget(id, true) }
        for show in [WidgetContent.Show.automatic, .today, .chosen] {
            let content = WidgetContent(data: data, today: today, show: show)
            XCTAssertEqual(content.tasks.map(\.id), ["open"])
            XCTAssertEqual(content.waitingCount, 2)
        }
    }

    func testComesBackOnTheDayToCheck() {
        let data = AppData(tasks: [task("a", .day(today + 20), waiting: Waiting(from: "הטכנאי", since: today - 3, checkOn: today + 1))])
        XCTAssertEqual(WeekPlan(tasks: data.tasks, week: today, today: today).left, 0)
        for day in [today + 1, today + 9] {
            let plan = WeekPlan(tasks: data.tasks, week: day, today: day)
            XCTAssertEqual(plan.days[day.weekday].open.map(\.id), ["a"])
            XCTAssertEqual(WidgetContent(data: data, today: day).tasks.map(\.id), ["a"])
            XCTAssertEqual(HebrewText.when(data.tasks[0], today: day), "היום")
            XCTAssertEqual(data.waitingTasks(today: day), [])
        }
        // Without a date of its own it is there once.
        var loose = data
        loose.tasks[0].schedule = .unplanned
        XCTAssertEqual(WidgetContent(data: loose, today: today + 1).tasks.count, 1)
        XCTAssertEqual(WeekPlan(tasks: loose.tasks, week: today, today: today + 1).open.count, 1)
    }

    func testLongOnesComeFirst() {
        var data = AppData(tasks: [
            task("checked", waiting: Waiting(since: today - 30, checkOn: today + 1)), task("new", waiting: Waiting(since: today)),
            task("six", waiting: Waiting(since: today - 6)), task("seven", waiting: Waiting(since: today - 7)),
            task("again", waiting: Waiting(since: today - 40, askedAgain: today - 1)),
        ])
        XCTAssertEqual(data.waitingTasks(today: today).map(\.id), ["seven", "checked", "six", "again", "new"])
        XCTAssertEqual(data.tasks.filter { data.isLong($0, today: today) }.map(\.id), ["seven"])
        data.waitingDays = 5
        XCTAssertEqual(data.tasks.filter { data.isLong($0, today: today) }.map(\.id), ["six", "seven"])
    }

    func testSearchAndExportFindIt() {
        var item = task("לקבל הצעת מחיר", waiting: Waiting(from: "הקבלן", since: today - 9, checkOn: today + 7))
        item.note = "לגג"
        let data = AppData(tasks: [item])
        XCTAssertEqual(data.search("קבלן").count, 1)
        let text = TasksText.text(data, today: today)
        XCTAssertTrue(text.contains("משימה פתוחה אחת"))
        XCTAssertTrue(text.contains("מחכה לתשובה מ: הקבלן, מאז 15 בדצמבר, לבדוק שוב ב-31 בדצמבר"))
    }

    /// An order made by hand must not lose the place of a task that waits.
    func testTheOrderByHandStays() {
        var data = AppData(tasks: [task("a"), task("b", waiting: Waiting(since: Day(.now))), task("c")])
        data.arrange(["a", "b", "c"])
        data.arrange(["c", "a"])
        XCTAssertEqual(data.openTasks(in: .all, order: .mine, today: today, withWaiting: true).map(\.id), ["c", "b", "a"])
    }

    // MARK: What can be done

    func testAnswers() {
        var data = AppData(tasks: [task("a", .day(today + 2), time: nine)])
        data.startWaiting("a", today: today - 5)
        data.startWaiting("a", today: today)
        XCTAssertEqual(data.tasks[0].waiting, Waiting(since: today - 5))
        data.checkAgain("a", on: today)
        XCTAssertTrue(data.tasks[0].needsCheck(on: today))
        // Asking again ends a day to check that came, and keeps the first day.
        data.askedAgain("a", today: today)
        XCTAssertEqual(data.tasks[0].waiting, Waiting(since: today - 5, askedAgain: today))
        XCTAssertEqual(data.tasks[0].waiting?.days(on: today + 2), 2)
        data.checkAgain("a", on: today + 4)
        data.askedAgain("a", today: today + 1)
        XCTAssertEqual(data.tasks[0].waiting?.checkOn, today + 4)
        data.gotAnswer("a")
        XCTAssertEqual(data.tasks[0], task("a", .day(today + 2), time: nine))
    }

    func testTomorrowOnlyMovesTheCheck() {
        var data = AppData(tasks: [task("a", .day(today - 1), waiting: Waiting(since: today - 3, checkOn: today))])
        data.moveToTomorrow("a", today: today)
        XCTAssertEqual(data.tasks[0].schedule, .day(today - 1))
        XCTAssertEqual(data.tasks[0].waiting?.checkOn, today + 1)
    }

    func testARepeatingTaskGoesOnWithoutTheMark() {
        var data = AppData(tasks: [task("a", .day(today), repeats: .weekly, waiting: Waiting(from: "הגנן", since: today - 1))])
        data.finish("a", today: today)
        XCTAssertNil(data.tasks[0].waiting)
        XCTAssertEqual(data.tasks[0].schedule, .day(today + 7))
        XCTAssertFalse(data.tasks[0].isDone)
    }

    func testADoneTaskDoesNotWait() {
        var data = AppData(tasks: [task("a", waiting: Waiting(since: today - 9))])
        data.finish("a", today: today)
        XCTAssertEqual(data.waitingTasks(today: today), [])
        XCTAssertEqual(notices(data), [])
        XCTAssertEqual(WeekPlan(tasks: data.tasks, week: today, today: today).done.count, 1)
    }

    // MARK: Reminders

    func testItsOwnReminderIsQuietUntilTheAnswer() {
        var data = AppData(tasks: [task("a", .day(today), time: noon), task("b", .day(today + 1), time: noon, repeats: .daily)])
        data.regularTime = noon
        XCTAssertFalse(Reminders.plan(data, today: today, now: nine).isEmpty)
        for id in ["a", "b"] { data.startWaiting(id, today: today) }
        XCTAssertEqual(Reminders.plan(data, today: today, now: nine), [])
        XCTAssertTrue(Reminders.isOver("a|\(today.iso)", data))
        // Also on the day to check.
        data.checkAgain("a", on: today)
        XCTAssertEqual(Reminders.plan(data, today: today, now: nine), [])
        data.tasks.removeLast()
        data.gotAnswer("a")
        XCTAssertEqual(Reminders.plan(data, today: today, now: nine).map(\.taskID), ["a"])
        XCTAssertEqual(Reminders.plan(data, today: today, now: ClockTime(hour: 13, minute: 0)!), [])
    }

    func testOneNoticeADayNamesEverything() {
        let data = AppData(tasks: [
            task("לקבל אישור", waiting: Waiting(from: "ועד הבית", since: today - 2)),
            task("לקבל הצעת מחיר", waiting: Waiting(from: "הקבלן", since: today - 9)),
            task("לברר על הספר", waiting: Waiting(since: today)),
        ])
        let plan = notices(data)
        XCTAssertEqual(plan.map(\.day), (0..<14).map { today + $0 })
        XCTAssertEqual(Set(plan.map(\.time)), [ClockTime(hour: 10, minute: 0)!])
        XCTAssertEqual(plan[0].title, "3 דברים מחכים לתשובה")
        XCTAssertEqual(plan[0].body, "הקבלן, 9 ימים: לקבל הצעת מחיר\nועד הבית, יומיים: לקבל אישור\nלברר על הספר, מהיום")
        // The numbers are right also when the app was not opened since.
        XCTAssertTrue(plan[5].body.hasPrefix("הקבלן, 14 ימים"))
        XCTAssertTrue(plan[1].body.hasSuffix("לברר על הספר, יום אחד"))
    }

    func testTheTimeAndTurningOff() {
        var data = AppData(tasks: [task("a", waiting: Waiting(since: today))])
        XCTAssertEqual(notices(data)[0].title, "דבר אחד מחכה לתשובה")
        XCTAssertEqual(notices(data, now: noon).first?.day, today + 1)
        data.waitingTime = ClockTime(hour: 18, minute: 30)
        XCTAssertEqual(notices(data, now: noon).first?.time.text, "18:30")
        data.waitingReminderOff = true
        XCTAssertEqual(notices(data), [])
        data.waitingReminderOff = nil
        data.remindersOff = true
        XCTAssertEqual(notices(data), [])
        XCTAssertEqual(notices(AppData(tasks: [task("a")])), [])
    }

    func testTheDayToCheckAndTheDailyOneAreOneNotice() {
        var data = AppData(tasks: [
            task("לקבוע מועד", waiting: Waiting(from: "הטכנאי", since: today - 3, checkOn: today + 1)),
            task("לקבל אישור", waiting: Waiting(from: "ועד הבית", since: today - 2)),
        ])
        let plan = notices(data)
        XCTAssertEqual(Set(plan.map(\.id)).count, plan.count)
        XCTAssertEqual(plan[0].title, "2 דברים מחכים לתשובה")
        XCTAssertEqual(plan[1].day, today + 1)
        XCTAssertEqual(plan[1].title, "לבדוק אם ענו: הטכנאי, ועוד אחד מחכה")
        XCTAssertEqual(plan[1].body, "לבדוק היום: הטכנאי, 4 ימים: לקבוע מועד\nועד הבית, 3 ימים: לקבל אישור")
        // The day to check notifies also without the daily one, and only once.
        data.waitingReminderOff = true
        XCTAssertEqual(notices(data).map(\.day), [today + 1])
        XCTAssertEqual(notices(data)[0].title, "לבדוק אם ענו: הטכנאי")
        XCTAssertEqual(notices(data)[0].body, "הטכנאי, 4 ימים: לקבוע מועד")
    }

    /// iOS keeps 64 waiting notifications, and 3 are for the renewal.
    func testEverythingFitsIntoTheLimit() {
        var data = AppData(tasks: (1...100).map { task("\($0)", .day(today + $0), time: noon) })
        data.tasks.append(task("a", waiting: Waiting(since: today)))
        let notices = notices(data)
        let reminders = Reminders.plan(data, today: today, now: nine, limit: Reminders.limit - notices.count)
        XCTAssertEqual(notices.count, 14)
        XCTAssertEqual(notices.count + reminders.count, Reminders.limit)
        XCTAssertEqual(reminders.first?.day, today + 1)
    }

    func testANoticeOnTheScreen() {
        var data = AppData(tasks: [task("a", waiting: Waiting(since: today))])
        let id = notices(data)[0].id
        XCTAssertTrue(WaitingNotice.isNotice(id))
        XCTAssertFalse(WaitingNotice.isNotice("a|\(today.iso)"))
        XCTAssertFalse(WaitingNotice.isOver(id, data, today: today))
        XCTAssertTrue(WaitingNotice.isOver(id, data, today: today + 1))
        data.gotAnswer("a")
        XCTAssertTrue(WaitingNotice.isOver(id, data, today: today))
    }

    // MARK: Todoist

    func testStaysOpenInTodoistWithANote() {
        var item = task("a", .day(today - 4), time: noon, waiting: Waiting(from: "הקבלן", since: today - 9))
        item.note = "לגג"
        func copy(_ day: Day) -> TodoistCopy.Item { TodoistCopy().item(for: item, in: AppData(), today: day) }
        XCTAssertFalse(copy(today).isDone)
        XCTAssertEqual(copy(today).labels, ["חשיבות_5", "מחכה_לתשובה"])
        XCTAssertEqual(copy(today).description, "מחכה לתשובה מ: הקבלן, מאז 2026-12-15\n\nלגג")
        XCTAssertNil(copy(today).due)
        // The same on the next day, or everything would be sent every day.
        XCTAssertEqual(copy(today), copy(today + 1))
        item.waiting?.checkOn = today + 3
        XCTAssertEqual(copy(today).due, "2026-12-27")
        item.waiting = nil
        XCTAssertEqual(copy(today).description, "לגג")
        XCTAssertEqual(copy(today).due, "2026-12-20T12:00:00")
        item.schedule = .week(today.weekStart)
        item.waiting = Waiting(since: today)
        XCTAssertEqual(copy(today).labels, ["חשיבות_5", "מחכה_לתשובה"])
    }

    func testLink() throws {
        let url = try XCTUnwrap(TaskLink.waiting)
        XCTAssertTrue(TaskLink.isWaiting(url))
        XCTAssertFalse(TaskLink.isAdd(url))
        XCTAssertNil(TaskLink.taskID(url))
    }
}
