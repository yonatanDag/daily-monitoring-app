import XCTest

final class TodoistReadingTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)
    private typealias Remote = TodoistCopy.Remote

    /// The phone and Todoist, alike and after the first reading.
    private struct Pair {
        var data: AppData
        var copy: TodoistCopy
        var items: [Remote.Item]
        var sections = [Remote.Section(id: "s1", name: "בית", project_id: "p", is_deleted: nil, is_archived: nil)]
        var remote: Remote {
            Remote(projects: [.init(id: "p", name: TodoistCopy.projectName, is_deleted: nil, is_archived: nil)], sections: sections, items: items)
        }
    }

    private func remote(
        _ item: TodoistCopy.Item, content: String? = nil, description: String? = nil, due: String?? = nil, labels: [String]? = nil,
        priority: Int? = nil, section: String?? = nil, checked: Bool = false
    ) -> Remote.Item {
        let due = due ?? item.due
        return Remote.Item(
            id: item.remoteID, project_id: "p", content: content ?? item.content, section_id: section ?? item.section, parent_id: nil,
            description: description ?? item.description, due: due.map { Remote.Due(date: $0) }, labels: labels ?? item.labels,
            priority: priority ?? item.priority, checked: checked, is_deleted: nil)
    }

    private func pair(_ tasks: [TaskItem], hasRead: Bool = true) -> Pair {
        let data = AppData(tasks: tasks, lists: [TaskList(id: "home", name: "בית", color: 0), TaskList(id: "new", name: "גינה", color: 1)])
        var copy = TodoistCopy(project: "p", sections: ["home": .init(remoteID: "s1", name: "בית")], isUnsure: false)
        copy.hasRead = hasRead
        for task in tasks {
            copy.items[task.id] = copy.item(for: task, in: data, today: today)
            copy.items[task.id]?.remoteID = "r-" + task.id
        }
        return Pair(data: data, copy: copy, items: tasks.filter { !$0.isDone }.map { remote(copy.items[$0.id]!) })
    }

    /// Reads, and takes what needs no decision. Returns the changes.
    @discardableResult
    private func read(_ pair: inout Pair, completed: [String: Date] = [:]) -> [OutsideChange] {
        let found = pair.copy.incoming(pair.remote, completed: completed, data: pair.data, today: today)
        pair.copy.pending = found.filter { $0.reason != nil }
        return found.filter { $0.reason == nil }.map { accept($0, &pair) }
    }

    @discardableResult
    private func accept(_ one: TodoistCopy.Incoming, _ pair: inout Pair) -> OutsideChange {
        let before = pair.data.task(one.key)
        pair.copy.take(one, into: &pair.data, today: today)
        return OutsideChange(date: .now, before: before, after: pair.data.task(one.key))
    }

    private func sent(_ pair: Pair) -> [String] { pair.copy.commands(for: pair.data, today: today).map(\.type) }

    private func task(_ id: String = "a", _ schedule: Schedule = .unplanned) -> TaskItem {
        TaskItem(id: id, title: "משימה \(id)", listID: "home", schedule: schedule, importance: 3)
    }

    func testNothingChanged() {
        var waiting = task("w", .week(today.weekStart))
        waiting.waiting = Waiting(from: "הבנק", since: today - 3, askedAgain: today - 1, checkOn: today + 2)
        waiting.note = "שורה\nועוד אחת"
        var weekly = task("r", .day(today))
        (weekly.repeats, weekly.time) = (.weekly, ClockTime(hour: 21, minute: 0))
        var pair = pair([task(), task("d", .day(today + 1)), task("o", .week(today.weekStart - 7)), waiting, weekly])
        let old = pair.data
        XCTAssertEqual(read(&pair), [])
        XCTAssertEqual(pair.copy.pending, [])
        XCTAssertEqual(pair.data, old)
        XCTAssertEqual(sent(pair), [])
    }

    func testEveryDetailArrives() {
        var pair = pair([task("a", .day(today))])
        let known = pair.copy.items["a"]!
        pair.items = [remote(
            known, content: "שם חדש", description: "הערה חדשה", due: "2026-12-27T10:30:00", labels: ["חשיבות_5", "agent"], section: .some(nil))]
        let changes = read(&pair)
        let after = pair.data.tasks[0]
        XCTAssertEqual(after.title, "שם חדש")
        XCTAssertEqual(after.note, "הערה חדשה")
        XCTAssertEqual(after.schedule, .day(today + 3))
        XCTAssertEqual(after.time, ClockTime(hour: 10, minute: 30))
        XCTAssertEqual(after.importance, 5)
        XCTAssertNil(after.listID)
        XCTAssertEqual(changes.map(\.kind), [.edited])
        XCTAssertEqual(changes[0].lines(pair.data, today: today).count, 5)
        // Only the priority is corrected, and the label of the agent stays there.
        let commands = pair.copy.commands(for: pair.data, today: today)
        XCTAssertEqual(commands.map(\.type), ["item_update"])
        XCTAssertEqual(Set(commands[0].args.keys), ["id", "priority"])
        XCTAssertEqual(pair.copy.items["a"]?.extraLabels, ["agent"])
        pair.data.tasks[0].importance = 1
        XCTAssertEqual(pair.copy.commands(for: pair.data, today: today)[0].args["labels"], .texts(["חשיבות_1", "agent"]))
    }

    func testThePhoneWinsInTheSameDetailAndOthersAreTaken() {
        var pair = pair([task("a", .day(today))])
        pair.items = [remote(pair.copy.items["a"]!, content: "מהסוכן", due: "2026-12-30")]
        pair.data.tasks[0].schedule = .day(today + 1)
        read(&pair)
        XCTAssertEqual(pair.data.tasks[0].title, "מהסוכן")
        XCTAssertEqual(pair.data.tasks[0].schedule, .day(today + 1))
        let commands = pair.copy.commands(for: pair.data, today: today)
        XCTAssertEqual(commands.map(\.args["due"]), [.due("2026-12-25")])
        XCTAssertEqual(commands[0].args.count, 2)
    }

    func testAPriorityAloneSetsTheImportance() {
        for (priority, importance) in [(4, 5), (3, 4), (1, 2)] {
            var pair = pair([task()])
            pair.items = [remote(pair.copy.items["a"]!, priority: priority)]
            read(&pair)
            XCTAssertEqual(pair.data.tasks[0].importance, importance)
        }
        // Without a label and with the same priority nothing is known.
        var pair = pair([task()])
        pair.items = [remote(pair.copy.items["a"]!, labels: [])]
        XCTAssertEqual(read(&pair), [])
        XCTAssertEqual(pair.data.tasks[0].importance, 3)
        XCTAssertEqual(sent(pair), ["item_update"])
    }

    func testDoneAndReopened() {
        var pair = pair([task("a", .day(today)), task("b")])
        pair.items.removeFirst()
        XCTAssertEqual(pair.copy.missing(pair.remote, pair.data), ["r-a"])
        let changes = read(&pair, completed: ["r-a": (today - 1).date()])
        XCTAssertEqual(changes.map(\.kind), [.done])
        XCTAssertEqual(pair.data.task("a")?.doneOn, today - 1)
        XCTAssertEqual(sent(pair), [])
        XCTAssertEqual(read(&pair), [])

        pair.items.append(remote(pair.copy.items["a"]!))
        XCTAssertEqual(read(&pair).map(\.kind), [.reopened])
        XCTAssertEqual(pair.data.task("a")?.isDone, false)
        XCTAssertEqual(sent(pair), [])
    }

    func testDoneOnThePhoneIsNotOpenedByAnOldCopy() {
        var pair = pair([task()])
        pair.data.finish("a", today: today)
        XCTAssertEqual(read(&pair), [])
        XCTAssertTrue(pair.data.tasks[0].isDone)
        XCTAssertEqual(sent(pair), ["item_complete"])
    }

    func testARepeatingTaskMovesOnAndOpensAgainInTodoist() {
        var daily = task("a", .day(today))
        daily.repeats = .daily
        var pair = pair([daily])
        pair.items = []
        XCTAssertEqual(read(&pair, completed: ["r-a": today.date()]).map(\.kind), [.done])
        XCTAssertEqual(pair.data.tasks[0].schedule, .day(today + 1))
        XCTAssertEqual(pair.data.tasks[0].log, [today])
        XCTAssertEqual(sent(pair), ["item_uncomplete"])
    }

    func testARepeatingTaskIsNotFinishedTwice() {
        var daily = task("a", .day(today))
        daily.repeats = .daily
        // Done on the phone and in Todoist for the same date.
        var both = pair([daily])
        both.items = []
        both.data.finish("a", today: today)
        XCTAssertEqual(read(&both, completed: ["r-a": today.date()]), [])
        XCTAssertEqual(both.copy.pending, [])
        XCTAssertEqual(both.data.tasks[0].schedule, .day(today + 1))
        XCTAssertEqual(sent(both), ["item_uncomplete"])

        // A date that did not come yet.
        daily.schedule = .day(today + 1)
        var early = pair([daily])
        early.items = []
        XCTAssertEqual(read(&early, completed: ["r-a": today.date()]), [])
        XCTAssertEqual(early.copy.pending?.map(\.reason), [.early])
        XCTAssertEqual(sent(early), [])
        early.copy.refuse(early.copy.pending![0])
        XCTAssertEqual(early.data.tasks[0].schedule, .day(today + 1))
        XCTAssertEqual(sent(early), ["item_uncomplete"])
    }

    /// Todoist still shows the date of yesterday, and midnight passed on the phone.
    private func afterMidnight() -> Pair {
        var daily = task("a", .day(today - 1))
        daily.repeats = .daily
        var pair = pair([daily])
        pair.data.roll(to: today)
        return pair
    }

    func testDoneInTodoistForYesterdayLeavesTodayOpen() {
        var pair = afterMidnight()
        pair.items = []
        let changes = read(&pair, completed: ["r-a": today.date()])
        XCTAssertEqual(changes.map(\.kind), [.done])
        XCTAssertEqual(changes[0].lines(pair.data, today: today).count, 1)
        XCTAssertEqual(pair.data.tasks[0].log, [today - 1])
        XCTAssertEqual(pair.data.tasks[0].schedule, .day(today))
        XCTAssertEqual(sent(pair), ["item_uncomplete"])
        changes[0].undo(in: &pair.data)
        XCTAssertEqual(pair.data.tasks[0].log, [])
        XCTAssertEqual(pair.data.tasks[0].missed, [today - 1])

        // Today was ticked on the phone in the meantime. It is not early, and nothing is asked.
        var both = afterMidnight()
        both.items = []
        both.data.finish("a", today: today)
        XCTAssertEqual(read(&both, completed: ["r-a": today.date()]).map(\.kind), [.done])
        XCTAssertEqual(both.data.tasks[0].log, [today - 1, today])
        XCTAssertEqual(both.data.tasks[0].schedule, .day(today + 1))
    }

    func testTickingYesterdayOnThePhoneDoesNotCloseTheTaskInTodoist() {
        var pair = afterMidnight()
        XCTAssertEqual(pair.copy.commands(for: pair.data, today: today).map(\.args["due"]), [.due(today.iso)])
        pair.data.finish("a", today: today, expected: .day(today - 1))
        XCTAssertEqual(read(&pair), [])
        let commands = pair.copy.commands(for: pair.data, today: today)
        XCTAssertEqual(commands.map(\.type), ["item_update"])
        XCTAssertEqual(commands[0].args["due"], .due(today.iso))
    }

    func testANewDateFromTodoistIsTakenAlsoAfterMidnight() {
        var pair = afterMidnight()
        pair.items = [remote(pair.copy.items["a"]!, due: (today + 2).iso)]
        XCTAssertEqual(read(&pair).map(\.kind), [.edited])
        XCTAssertEqual(pair.data.tasks[0].schedule, .day(today + 2))
    }

    func testADeletionAlwaysAsks() {
        var pair = pair([task("a"), task("b")])
        pair.items.removeFirst()
        XCTAssertEqual(read(&pair), [])
        XCTAssertEqual(pair.data.tasks.count, 2)
        XCTAssertEqual(pair.copy.pending?.map(\.reason), [.deleted])
        XCTAssertEqual(sent(pair), [])
        // The question stays, and is asked once.
        read(&pair)
        XCTAssertEqual(pair.copy.pending?.count, 1)

        var no = pair
        no.copy.refuse(no.copy.pending![0])
        XCTAssertEqual(sent(no), ["item_add"])
        let change = accept(pair.copy.pending![0], &pair)
        XCTAssertEqual(change.kind, .deleted)
        XCTAssertEqual(pair.data.tasks.map(\.id), ["b"])
        XCTAssertEqual(sent(pair), [])
        change.undo(in: &pair.data)
        XCTAssertEqual(sent(pair), ["item_add"])
    }

    func testTheFirstReadingAsksAboutEverything() {
        var pair = pair([task("a"), task("b"), task("c")], hasRead: false)
        let old = pair.data
        pair.items = [remote(pair.copy.items["b"]!, content: "אחר"), remote(pair.copy.items["c"]!)]
        XCTAssertEqual(read(&pair, completed: ["r-a": today.date()]), [])
        XCTAssertEqual(pair.data, old)
        XCTAssertEqual(pair.copy.pending?.map(\.reason), [.first, .first])
        // They still ask after the first reading, and nothing is sent for them.
        pair.copy.hasRead = true
        read(&pair, completed: ["r-a": today.date()])
        XCTAssertEqual(pair.data, old)
        XCTAssertEqual(pair.copy.pending?.count, 2)
        XCTAssertEqual(sent(pair), [])
        accept(pair.copy.pending![0], &pair)
        XCTAssertEqual(pair.data.task("a")?.isDone, true)
        pair.copy.refuse(pair.copy.pending![0])
        XCTAssertEqual(pair.copy.pending, [])
        XCTAssertEqual(pair.data.task("b")?.title, "משימה b")
        XCTAssertEqual(sent(pair), ["item_update"])
    }

    func testManyChangesAsk() {
        let tasks = (0..<12).map { task("\($0)") }
        var pair = pair(tasks)
        pair.items = tasks.map { remote(pair.copy.items[$0.id]!, content: "חדש \($0.id)") }
        XCTAssertEqual(read(&pair), [])
        XCTAssertEqual(pair.copy.pending?.count, 12)
        pair.copy.pending = nil
        pair.items = Array(pair.items.prefix(10)) + tasks.suffix(2).map { remote(pair.copy.items[$0.id]!) }
        XCTAssertEqual(read(&pair).count, 10)
    }

    func testANewTaskWithANewList() {
        var pair = pair([task()])
        pair.sections.append(.init(id: "s2", name: "גינה", project_id: "p", is_deleted: nil, is_archived: nil))
        pair.sections.append(.init(id: "s3", name: "טיול", project_id: "p", is_deleted: nil, is_archived: nil))
        func new(_ id: String, _ section: String?, _ parent: String? = nil, _ content: String? = nil) -> Remote.Item {
            Remote.Item(
                id: id, project_id: "p", content: content ?? "חדשה \(id)", section_id: section, parent_id: parent, description: nil,
                due: .init(date: "2026-12-25"), labels: ["חשיבות_4"], priority: 1, checked: false, is_deleted: false)
        }
        pair.items += [new("1", "s2"), new("2", "s3"), new("3", nil), new("4", nil, "3"), new("5", nil, nil, "משימה a")]
        XCTAssertEqual(read(&pair).map(\.kind), [.added, .added, .added])
        XCTAssertEqual(pair.data.lists.map(\.name), ["בית", "גינה", "טיול"])
        XCTAssertEqual(pair.data.task("todoist-1")?.listID, "new")
        XCTAssertEqual(pair.data.list(pair.data.task("todoist-2")?.listID)?.name, "טיול")
        XCTAssertEqual(pair.data.task("todoist-3")?.schedule, .day(today + 1))
        XCTAssertEqual(pair.data.task("todoist-3")?.importance, 4)
        XCTAssertNil(pair.data.task("todoist-4"))
        // The same name is already here.
        XCTAssertEqual(pair.copy.pending?.map(\.reason), [.twin])
        // Only the priorities are corrected. Nothing is added a second time.
        XCTAssertEqual(Set(sent(pair)), ["item_update"])
        XCTAssertEqual(read(&pair), [])
        XCTAssertEqual(pair.data.tasks.count, 4)
        pair.copy.refuse(pair.copy.pending![0])
        XCTAssertTrue(sent(pair).contains("item_delete"))
    }

    func testStoppedInTheMiddleAddsNothingTwice() {
        var pair = pair([])
        pair.items = [Remote.Item(
            id: "1", project_id: "p", content: "חדשה", section_id: nil, parent_id: nil, description: nil, due: nil, labels: nil,
            priority: nil, checked: nil, is_deleted: nil)]
        let old = pair.copy
        XCTAssertEqual(read(&pair).count, 1)
        pair.copy = old
        XCTAssertEqual(read(&pair), [])
        XCTAssertEqual(pair.data.tasks.count, 1)
        XCTAssertEqual(pair.copy.items.count, 1)
    }

    func testWaiting() {
        var pair = pair([task("a", .day(today))])
        let known = pair.copy.items["a"]!
        pair.items = [remote(known, description: "מחכה לתשובה מ: הבנק\n\nשלחתי מייל", labels: known.labels + ["מחכה_לתשובה"])]
        XCTAssertEqual(read(&pair).count, 1)
        XCTAssertEqual(pair.data.tasks[0].waiting, Waiting(from: "הבנק", since: today))
        XCTAssertEqual(pair.data.tasks[0].note, "שלחתי מייל")
        XCTAssertEqual(pair.data.tasks[0].schedule, .day(today))

        // What the phone sends, and then a day to check, and then an answer.
        let waiting = pair.copy.item(for: pair.data.tasks[0], in: pair.data, today: today)
        pair.copy.items["a"] = waiting
        pair.copy.items["a"]?.remoteID = "r-a"
        pair.items = [remote(pair.copy.items["a"]!, due: "2026-12-28")]
        read(&pair)
        XCTAssertEqual(pair.data.tasks[0].waiting?.checkOn, today + 4)
        XCTAssertEqual(pair.data.tasks[0].schedule, .day(today))
        XCTAssertEqual(sent(pair), [])
        pair.items = [remote(pair.copy.items["a"]!, labels: ["חשיבות_3"])]
        read(&pair)
        XCTAssertNil(pair.data.tasks[0].waiting)
        XCTAssertEqual(pair.data.tasks[0].note, "שלחתי מייל")
        XCTAssertEqual(pair.data.tasks[0].schedule, .day(today))
    }

    func testAWeekThatGetsADay() {
        var pair = pair([task("a", .week(today.weekStart))])
        pair.items = [remote(pair.copy.items["a"]!, due: "2026-12-25")]
        read(&pair)
        XCTAssertEqual(pair.data.tasks[0].schedule, .day(today + 1))
        pair.items = [remote(pair.copy.items["a"]!, due: .some(nil))]
        read(&pair)
        XCTAssertEqual(pair.data.tasks[0].schedule, .unplanned)
    }

    func testUndoKeepsWhatThePersonChangedSince() {
        var pair = pair([task("a", .day(today))])
        pair.items = [remote(pair.copy.items["a"]!, content: "אחר", due: "2026-12-30")]
        let change = read(&pair)[0]
        pair.data.tasks[0].title = "שלי"
        XCTAssertTrue(change.canUndo(pair.data))
        change.undo(in: &pair.data)
        XCTAssertEqual(pair.data.tasks[0].title, "שלי")
        XCTAssertEqual(pair.data.tasks[0].schedule, .day(today))
        XCTAssertFalse(change.canUndo(pair.data))
        // It goes back to Todoist as well.
        XCTAssertEqual(sent(pair), ["item_update"])
    }

    func testABackupDeletesNothingInTodoist() {
        var pair = pair([task("a"), task("b")])
        pair.data.tasks.removeLast()
        pair.copy.restored(pair.data)
        pair.copy.adopt(pair.remote, for: pair.data, today: today)
        XCTAssertEqual(read(&pair), [])
        XCTAssertEqual(pair.copy.pending?.map(\.key), ["todoist-r-b"])
        XCTAssertEqual(sent(pair), [])
    }

    func testReadsAnOlderFileAndAnswers() throws {
        let old = #"{"project":"p","sections":{},"isUnsure":false,"items":{"a":{"remoteID":"r","content":"א","description":"","labels":[],"priority":1,"isDone":false}}}"#
        let copy = try JSONDecoder().decode(TodoistCopy.self, from: Data(old.utf8))
        XCTAssertNil(copy.hasRead)
        XCTAssertEqual(copy.items["a"]?.remoteID, "r")
        func task(_ text: String) throws -> TodoistTask { try JSONDecoder().decode(TodoistTask.self, from: Data(text.utf8)) }
        XCTAssertEqual(
            try task(#"{"id":"r","checked":true,"completed_at":"2026-12-29T18:41:23.349000Z"}"#).finished,
            try Date("2026-12-29T18:41:23Z", strategy: .iso8601))
        XCTAssertNil(try task(#"{"id":"r","checked":true,"is_deleted":true}"#).finished)
        XCTAssertNil(try task(#"{"id":"r","checked":false}"#).finished)
        XCTAssertEqual(TodoistCopy.localDue("2026-12-24"), "2026-12-24")
        XCTAssertEqual(TodoistCopy.localDue("2026-12-24T18:30:00.000000"), "2026-12-24T18:30:00")
        let noon = try Date("2026-12-24T10:00:00Z", strategy: .iso8601)
        XCTAssertEqual(TodoistCopy.localDue("2026-12-24T10:00:00.000000Z"), "\(Day(noon).iso)T\(ClockTime(noon).text):00")
        XCTAssertEqual(TodoistRequest.task("r1", key: "k").url?.absoluteString, "https://api.todoist.com/api/v1/tasks/r1")
    }
}
