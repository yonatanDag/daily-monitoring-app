import XCTest

/// All tasks and names here are invented.
final class WaitingTextTests: XCTestCase {
    /// Thursday 24 December 2026.
    private let today = Day(year: 2026, month: 12, day: 24)
    private let noon = ClockTime(hour: 12, minute: 0)!

    private func line(_ text: String) throws -> PastedTasks.Line {
        let lines = PastedTasks(text, today: today, now: noon).lines
        XCTAssertEqual(lines.count, 1)
        return try XCTUnwrap(lines.first)
    }

    // MARK: Pasted lines

    func testWhoAndWhen() throws {
        let found = try line("- לקבל אישור מהבנק מחכה לבנק לבדוק ב-10.1")
        XCTAssertEqual(found.title, "לקבל אישור מהבנק")
        XCTAssertEqual(found.waiting, Waiting(from: "בנק", since: today, checkOn: Day(year: 2027, month: 1, day: 10)))
        XCTAssertEqual(found.schedule, .unplanned)
        XCTAssertNil(found.time)
    }

    func testTheNames() throws {
        for (text, name) in [
            "לתשובה מהבנק": "הבנק", "לתשובה": nil, "לדני כהן": "דני כהן", "ל: הקבלן": "הקבלן",
            "לתשובה של ועד הבית": "ועד הבית", "לתשובה מ: הגנן": "הגנן", "למענה מהעירייה": "העירייה",
        ] as [String: String?] {
            XCTAssertEqual(try line("לברר מחכה \(text)").waiting, Waiting(from: name, since: today), text)
        }
    }

    func testTheDayToCheck() throws {
        for (text, day) in [
            "ב-10.1": Day(year: 2027, month: 1, day: 10), "ב-30/12": Day(year: 2026, month: 12, day: 30), "ב24.12": today,
            "שוב ב-3.2.27": Day(year: 2027, month: 2, day: 3), "מחר": today + 1, "ביום ראשון": today + 3,
        ] {
            let found = try line("לברר מחכה לבנק לבדוק \(text) חשיבות 4")
            XCTAssertEqual(found.waiting?.checkOn, day, text)
            XCTAssertEqual(found.waiting?.from, "בנק", text)
            XCTAssertEqual(found.importance, 4, text)
            XCTAssertEqual(found.schedule, .unplanned, text)
        }
        XCTAssertNil(try line("לברר מחכה לבנק לבדוק ב-32.1").waiting?.checkOn)
    }

    func testTheRestOfTheLineIsReadToo() throws {
        let before = try line("לברר מחר ב-10:00 חשיבות 2 מחכה לבנק")
        XCTAssertEqual([before.title, before.waiting?.from], ["לברר", "בנק"])
        XCTAssertEqual(before.schedule, .day(today + 1))
        XCTAssertEqual(before.time?.text, "10:00")
        XCTAssertEqual(before.importance, 2)
        let after = try line("לברר מחכה לבנק חשיבות 5")
        XCTAssertEqual(after.waiting?.from, "בנק")
        XCTAssertEqual(after.importance, 5)
    }

    func testOtherLinesStayAsTheyAre() throws {
        for text in ["מחכה לתשובה", "לקנות מתנה למי שמחכה לתינוק", "לבדוק ב-10.1 את הדוד", "לקרוא"] {
            let found = try line(text)
            XCTAssertNil(found.waiting, text)
            XCTAssertEqual(found.title, text)
        }
    }

    func testAnUpdateKeepsTheFirstDay() {
        var data = AppData(tasks: [
            TaskItem(id: "a", title: "לברר", waiting: Waiting(from: "הבנק", since: today - 9)), TaskItem(id: "b", title: "לתאם"),
        ])
        data.add(PastedTasks("לברר מחכה לתשובה לבדוק מחר\nלתאם מחכה לדני\nלקנות", today: today, now: noon), to: nil)
        XCTAssertEqual(data.tasks.count, 3)
        XCTAssertEqual(data.tasks[0].waiting, Waiting(from: "הבנק", since: today - 9, checkOn: today + 1))
        XCTAssertEqual(data.tasks[1].waiting, Waiting(from: "דני", since: today))
        XCTAssertNil(data.tasks[2].waiting)
        // A line without it does not end the waiting.
        data.add(PastedTasks("לברר חשיבות 4", today: today, now: noon), to: nil)
        XCTAssertNotNil(data.tasks[0].waiting)
    }

    // MARK: Messages for an agent

    private var roof: TaskItem {
        TaskItem(id: "a", title: "לקבל הצעת מחיר", note: " לגג \n", listID: "x", steps: [Step(title: "למדוד", isDone: true), Step(title: "להשוות")],
                 waiting: Waiting(from: "הקבלן", since: today - 9))
    }

    func testTheCheckHasEverything() {
        let data = AppData(tasks: [roof], lists: [TaskList(id: "x", name: "בית", color: 0)])
        let text = AgentMessage.check([roof], data: data, today: today)
        XCTAssertTrue(text.contains("""
            המשימה: לקבל הצעת מחיר
            ממי מחכים: הקבלן
            מחכים מאז: יום שלישי, 15 בדצמבר 2026
            כמה זמן עבר: 9 ימים
            רשימה: בית
            פרטים: לגג
            צעדים שנשארו: להשוות
            """))
        for part in ["אם כבר הגיעה תשובה, למשל במייל", "לא לשלוח אותה בלי אישור שלי", "למי לפנות", "ומה להגיד"] {
            XCTAssertTrue(text.contains(part), part)
        }
    }

    func testTheCheckOfMany() {
        var again = TaskItem(id: "b", title: "לתאם", waiting: Waiting(since: today - 5, askedAgain: today))
        again.importance = 2
        let text = AgentMessage.check([roof, again], data: AppData(), today: today)
        XCTAssertTrue(text.contains("1. לקבל הצעת מחיר\n"))
        XCTAssertTrue(text.contains("2. לתאם\nממי מחכים: לא כתוב"))
        XCTAssertTrue(text.contains("פניתי שוב: יום חמישי, 24 בדצמבר 2026\nכמה זמן עבר מהפנייה האחרונה: פניתי היום"))
    }

    /// What the agent copies from the example updates the task.
    func testTheExampleIsReadByTheApp() throws {
        let text = AgentMessage.check([roof], data: AppData(), today: today)
        let last = try XCTUnwrap(text.split(separator: "\n").last)
        XCTAssertEqual(last, "לקבל הצעת מחיר מחכה לתשובה מהקבלן לבדוק ב-27.12")
        var data = AppData(tasks: [roof])
        data.add(PastedTasks(String(last), today: today, now: noon), to: nil)
        XCTAssertEqual(data.tasks.count, 1)
        XCTAssertEqual(data.tasks[0].waiting, Waiting(from: "הקבלן", since: today - 9, checkOn: today + 3))
    }

    func testTheRegularMessagesSayItToo() {
        let summary = "מחכה לתשובה מ: הקבלן, מאז 15 בדצמבר, 9 ימים"
        XCTAssertTrue(AgentMessage.text(for: roof, list: "בית", today: today).contains("\n\(summary)\n"))
        XCTAssertTrue(AgentMessage.text(for: [roof], data: AppData(), today: today).contains("- לקבל הצעת מחיר (\(summary)). לגג"))
        XCTAssertFalse(AgentMessage.text(for: TaskItem(title: "לסדר"), list: "בית", today: today).contains("מחכה"))
    }

    // MARK: Rows in the widget

    private func content(_ importances: [Int?], waiting: Int, order: WidgetContent.Order = .byImportance, show: WidgetContent.Show = .automatic) -> WidgetContent {
        let tasks = importances.enumerated().map { index, importance in
            TaskItem(id: "t\(index)", title: "t", createdAt: Date(timeIntervalSinceReferenceDate: Double(index)), importance: importance)
        }
        let away = (0..<waiting).map { TaskItem(id: "w\($0)", title: "w", importance: 1, waiting: Waiting(since: today - 20 + $0)) }
        return WidgetContent(data: AppData(tasks: tasks + away), today: today, show: show, order: order)
    }

    func testWhatWaitsComesBefore3AndLess() {
        let all = content([3, 5, 1, 4, nil], waiting: 2)
        XCTAssertEqual(all.rows(8).map(\.id), ["t1", "t3", "w0", "w1", "t0", "t4", "t2"])
        // It takes the places of 3 and less only.
        XCTAssertEqual(all.rows(5).map(\.id), ["t1", "t3", "w0", "w1", "t0"])
        XCTAssertEqual(all.rows(4).map(\.id), ["t1", "t3", "w0", "w1"])
        XCTAssertEqual(all.rows(3).map(\.id), ["t1", "t3", "w0"])
        XCTAssertEqual(all.rows(2).map(\.id), ["t1", "t3"])
        XCTAssertEqual(all.rows(1).map(\.id), ["t1"])
        // It still does not count as something left to do.
        XCTAssertEqual(all.left, 5)
    }

    func testANearDayCountsAsInTheNumberOnTheRow() {
        var data = AppData(tasks: [
            TaskItem(id: "today", title: "a", schedule: .day(today), importance: 2), TaskItem(id: "later", title: "b", importance: 3),
            TaskItem(id: "w", title: "c", waiting: Waiting(since: today)),
        ])
        XCTAssertEqual(WidgetContent(data: data, today: today, order: .byImportance).rows(8).map(\.id), ["today", "w", "later"])
        // On the day to check it is a task of today, and there once.
        data.checkAgain("w", on: today)
        let rows = WidgetContent(data: data, today: today, order: .byImportance).rows(8)
        XCTAssertEqual(rows.count, 3)
        XCTAssertFalse(rows.contains { if case .waiting = $0 { true } else { false } })
    }

    func testInOtherOrdersTheTasksKeepTheirs() {
        XCTAssertEqual(content([3, 5, 1, 4], waiting: 1, order: .byDate).rows(8).map(\.id), ["t1", "t3", "t0", "t2", "w0"])
        XCTAssertEqual(content([3, 5, 1, 4], waiting: 1, order: .byDate).rows(3).map(\.id), ["t1", "t3", "w0"])
        XCTAssertEqual(content([3, 5], waiting: 0).rows(1).map(\.id), ["t1"])
        XCTAssertEqual(content([], waiting: 3).rows(2).map(\.id), ["w0", "w1"])
    }

    func testOnlyTheAutomaticWidgetHasThem() {
        for show in [WidgetContent.Show.today, .chosen] {
            XCTAssertEqual(content([3], waiting: 2, show: show).waiting, [])
            XCTAssertEqual(content([3], waiting: 2, show: show).waitingCount, 2)
        }
        XCTAssertTrue(content([3], waiting: 0, show: .chosen).isNothingChosen)
        XCTAssertFalse(content([3], waiting: 0).isNothingChosen)
        var data = AppData(tasks: [TaskItem(id: "a", title: "a")])
        data.widgetMode = .chosen
        XCTAssertTrue(WidgetContent(data: data, today: today).isNothingChosen)
        data.setInWidget("a", true)
        XCTAssertFalse(WidgetContent(data: data, today: today).isNothingChosen)
    }

    func testATimeNeedsADayAlsoWhenTheyComeFromTwoPlaces() {
        let text = "לשלוח טופס השבוע מחכה לבנק ב-10:00"
        let line = PastedTasks(text, today: today, now: ClockTime(hour: 8, minute: 0)!).lines[0]
        XCTAssertEqual(line.schedule, .week(today.weekStart))
        XCTAssertNil(line.time)
    }
}
