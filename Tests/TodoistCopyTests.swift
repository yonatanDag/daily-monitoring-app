import XCTest

final class TodoistCopyTests: XCTestCase {
    private let today = Day(year: 2026, month: 12, day: 24)
    private let noon = ClockTime(hour: 12, minute: 30)

    /// A small Todoist that does what it is told.
    private struct Server {
        var names: [String: String] = [:]
        var sections: [String: String] = [:]
        var parents: [String: String] = [:]
        var done: Set<String> = []
        var log: [String] = []
        private var last = 0

        mutating func answer(_ commands: [TodoistCopy.Command]) -> TodoistCopy.Reply {
            var reply = TodoistCopy.Reply(sync_status: [:], temp_id_mapping: [:])
            for command in commands {
                log.append(command.type)
                reply.sync_status[command.uuid] = .done
                var id = ""
                if case .text(let value)? = command.args["id"] { id = value }
                if let temp = command.temp_id {
                    last += 1
                    id = "r\(last)"
                    reply.temp_id_mapping?[temp] = id
                }
                if case .text(let name)? = command.args["content"] ?? command.args["name"] { names[id] = name }
                if case .text(let section)? = command.args["section_id"] { sections[id] = section }
                if case .text(let parent)? = command.args["parent_id"] { parents[id] = parent }
                switch command.type {
                case "item_complete": done.formUnion([id] + parents.filter { $0.value == id }.map(\.key))
                case "item_uncomplete": done.remove(id)
                case "item_delete": names[id] = nil
                default: break
                }
            }
            return reply
        }
    }

    /// Sends until nothing is left. Returns the kinds of commands that were sent.
    @discardableResult
    private func send(_ data: AppData, _ copy: inout TodoistCopy, _ server: inout Server) -> [String] {
        server.log = []
        for _ in 0..<20 {
            copy.tidy(data)
            let commands = copy.commands(for: data, today: today)
            if commands.isEmpty { return server.log }
            XCTAssertEqual(copy.apply(server.answer(commands), to: commands), [])
        }
        XCTFail("It never ends")
        return server.log
    }

    private func sample() -> AppData {
        AppData(tasks: [
            TaskItem(
                id: "a", title: "להזמין שולחן #4 ", note: "ליד החלון", listID: "home", schedule: .day(today), time: noon,
                repeats: .weekly, steps: [Step(id: "1", title: "להתקשר"), Step(id: "2", title: "לברר", isDone: true)], importance: 5),
            TaskItem(id: "b", title: "לקרוא"),
            TaskItem(id: "c", title: "ישנה", isDone: true, doneOn: today - 1),
        ], lists: [TaskList(id: "home", name: "בית", color: 0), TaskList(id: "empty", name: "גינה", color: 1)])
    }

    func testATaskWithEveryDetail() {
        let data = sample()
        let item = TodoistCopy().item(for: data.tasks[0], in: data, today: today)
        XCTAssertEqual(item.content, "להזמין שולחן #4")
        XCTAssertEqual(item.description, "ליד החלון")
        XCTAssertEqual(item.due, "2026-12-24T12:30:00")
        XCTAssertEqual(item.labels, ["חשיבות_5", "כל_שבוע"].sorted())
        XCTAssertEqual(item.priority, 4)
    }

    func testAWeekEndsOnItsSaturdayAndAnOldOneIsThisWeek() {
        func item(_ schedule: Schedule, _ importance: Int? = nil) -> TodoistCopy.Item {
            TodoistCopy().item(for: TaskItem(title: "א", schedule: schedule, importance: importance), in: AppData(), today: today)
        }
        XCTAssertEqual(item(.week(today.weekStart)).due, "2026-12-26")
        XCTAssertEqual(item(.week(today.weekStart - 14)).due, "2026-12-26")
        XCTAssertEqual(item(.week(today.weekStart + 7)).due, "2027-01-02")
        XCTAssertEqual(item(.week(today.weekStart)).labels, ["במהלך_השבוע"])
        XCTAssertNil(item(.unplanned).due)
        XCTAssertEqual([1, 2, 3, 4, 5].map { item(.unplanned, $0).priority }, [1, 1, 2, 3, 4])
        XCTAssertEqual(item(.unplanned).priority, 1)
    }

    func testCopiesOpenTasksOnceAndThenNothing() {
        var copy = TodoistCopy(), server = Server()
        let data = sample()
        XCTAssertEqual(send(data, &copy, &server), ["project_add", "section_add", "item_add", "item_add", "item_add"])
        XCTAssertEqual(server.names.values.sorted(), [TodoistCopy.projectName, "בית", "להזמין שולחן #4", "להתקשר", "לקרוא"].sorted())
        XCTAssertEqual(copy.items["b"]?.section, nil)
        XCTAssertEqual(server.parents.values.first, copy.items["a"]?.remoteID)
        XCTAssertEqual(copy.openCount(data), 2)
        XCTAssertEqual(send(data, &copy, &server), [])
        XCTAssertEqual(copy.commands(for: AppData(), today: today).count, 2)
        XCTAssertEqual(TodoistCopy().commands(for: AppData(), today: today), [])
    }

    func testOnlyWhatChangedIsSent() throws {
        var copy = TodoistCopy(), server = Server()
        var data = sample()
        send(data, &copy, &server)
        data.reschedule("a", to: .unplanned)
        copy.tidy(data)
        let commands = copy.commands(for: data, today: today)
        XCTAssertEqual(commands.map(\.type), ["item_update"])
        XCTAssertEqual(commands[0].args["due"], .due(nil))
        XCTAssertEqual(Set(commands[0].args.keys), ["id", "due", "labels"])
        let json = String(decoding: try JSONEncoder().encode(commands), as: UTF8.self)
        XCTAssertTrue(json.contains(#""due":null"#))
        XCTAssertFalse(json.contains("result"))
    }

    func testFinishingAndReopening() {
        var copy = TodoistCopy(), server = Server()
        var data = sample()
        data.tasks[0].repeats = nil
        send(data, &copy, &server)
        data.finish("a", today: today)
        XCTAssertEqual(send(data, &copy, &server), ["item_complete"])
        XCTAssertEqual(server.done.count, 2)
        data.reopen("a", today: today)
        XCTAssertEqual(send(data, &copy, &server), ["item_uncomplete", "item_uncomplete"])
        XCTAssertEqual(server.done, [])
        // A done task that is deleted on the phone stays in the history of Todoist.
        data.finish("b", today: today)
        send(data, &copy, &server)
        data.tasks.removeAll { $0.id == "b" }
        XCTAssertEqual(send(data, &copy, &server), [])
        XCTAssertNil(copy.items["b"])
    }

    func testARepeatingTaskMovesToItsNextDate() {
        var copy = TodoistCopy(), server = Server()
        var data = sample()
        send(data, &copy, &server)
        data.finish("a", today: today)
        // The second step was done and is open again, so it is new in Todoist.
        XCTAssertEqual(send(data, &copy, &server), ["item_update", "item_add"])
        XCTAssertEqual(copy.items["a"]?.due, "2026-12-31T12:30:00")
        XCTAssertEqual(server.done, [])
    }

    func testDeletingMovingAndRenaming() {
        var copy = TodoistCopy(), server = Server()
        var data = sample()
        send(data, &copy, &server)
        data.lists[0].name = "הבית"
        data.tasks[1].listID = "empty"
        XCTAssertEqual(send(data, &copy, &server), ["section_update", "section_add", "item_move"])
        data.deleteList("home")
        XCTAssertEqual(send(data, &copy, &server), ["item_move"])
        XCTAssertNil(copy.items["a"]?.section)
        // One command takes the task and its steps.
        data.tasks.removeAll { $0.id == "a" }
        XCTAssertEqual(send(data, &copy, &server), ["item_delete"])
        XCTAssertEqual(Array(copy.items.keys), ["b"])
    }

    func testALostAnswerDoesNotCopyTwice() throws {
        var copy = TodoistCopy(), server = Server()
        let data = sample()
        send(data, &copy, &server)
        let remote = try JSONDecoder().decode(TodoistCopy.Remote.self, from: Data("""
            {"projects":[{"id":"old","name":"המשימות שלי"},{"id":"p","name":"\(TodoistCopy.projectName)","is_deleted":false}],
             "sections":[{"id":"s","name":"בית","project_id":"p"},{"id":"s2","name":"בית","project_id":"old"}],
             "items":[
              {"id":"x","project_id":"old","content":"לקרוא"},
              {"id":"i1","project_id":"p","section_id":"s","content":"להזמין שולחן #4","description":"ליד החלון","priority":4,
               "labels":["כל_שבוע","חשיבות_5"],"due":{"date":"2026-12-24T12:30:00","is_recurring":false}},
              {"id":"i2","project_id":"p","section_id":"s","parent_id":"i1","content":"להתקשר"},
              {"id":"i3","project_id":"p","section_id":null,"content":"לקרוא","priority":1,"labels":[],"due":null},
              {"id":"i4","project_id":"p","content":"של הסוכן"}]}
            """.utf8))
        var fresh = TodoistCopy()
        fresh.adopt(remote, for: data, today: today)
        XCTAssertFalse(fresh.isUnsure)
        XCTAssertEqual(fresh.project, "p")
        XCTAssertEqual(fresh.items.mapValues(\.remoteID), ["a": "i1", "a/1": "i2", "b": "i3"])
        XCTAssertEqual(fresh.commands(for: data, today: today), [])
        // The project is not in this account, so what was known about it does not count.
        copy.project = "gone"
        copy.adopt(remote, for: data, today: today)
        XCTAssertEqual(copy, fresh)
    }

    func testErrors() throws {
        var copy = TodoistCopy(isUnsure: false), server = Server()
        var data = sample()
        send(data, &copy, &server)
        data.tasks[0].title = "חדש"
        data.tasks[1].title = "גם חדש"
        let commands = copy.commands(for: data, today: today)
        let reply = try JSONDecoder().decode(TodoistCopy.Reply.self, from: Data("""
            {"sync_status":{"\(commands[0].uuid)":{"error_tag":"ITEM_NOT_FOUND","error":"Task not found","http_code":404},
             "\(commands[1].uuid)":{"error":"Bad","error_code":20,"http_code":400}},"full_sync":true}
            """.utf8))
        XCTAssertEqual(copy.apply(reply, to: commands), ["Bad"])
        XCTAssertTrue(copy.isUnsure)
        // Deleted in Todoist and still open here, with its step.
        XCTAssertEqual(copy.items.keys.sorted(), ["b"])
        XCTAssertEqual(copy.items["b"]?.content, "לקרוא")
        // An unknown id is not guessed.
        let adding = Array(copy.commands(for: data, today: today).prefix(1))
        XCTAssertEqual(adding.map(\.type), ["item_add"])
        copy.isUnsure = false
        XCTAssertEqual(copy.apply(TodoistCopy.Reply(sync_status: [adding[0].uuid: .done], temp_id_mapping: nil), to: adding), [])
        XCTAssertTrue(copy.isUnsure)
        XCTAssertNil(copy.items["a"])
    }

    func testManyTasksGoInParts() {
        var copy = TodoistCopy(), server = Server()
        let data = AppData(tasks: (0..<200).map { TaskItem(id: "\($0)", title: "משימה \($0)") })
        XCTAssertEqual(send(data, &copy, &server).count, 201)
        XCTAssertLessThanOrEqual(copy.commands(for: AppData(), today: today).count, 100)
    }

    func testTheRequest() throws {
        let command = TodoistCopy.Command(type: "item_add", uuid: "u", args: ["content": .text("א+ב & ג")], result: .project)
        let request = try TodoistRequest.send([command], key: "secret")
        let body = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
        XCTAssertTrue(body.hasPrefix("commands=%5B%7B"))
        XCTAssertFalse(body.contains("+") || body.contains("&") || body.contains("secret"))
        XCTAssertTrue(try XCTUnwrap(body.removingPercentEncoding).contains("א+ב & ג"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
    }

    func testSurvivesSaving() throws {
        var copy = TodoistCopy(), server = Server()
        send(sample(), &copy, &server)
        XCTAssertEqual(try JSONDecoder().decode(TodoistCopy.self, from: JSONEncoder().encode(copy)), copy)
    }

    func testASectionThatWasDeletedInTodoistIsMadeAgain() throws {
        let data = AppData(tasks: [TaskItem(id: "a", title: "a", listID: "x")], lists: [TaskList(id: "x", name: "x", color: 0)])
        var copy = TodoistCopy(project: "p", sections: ["x": .init(remoteID: "gone", name: "x")])
        let remote = try JSONDecoder().decode(TodoistCopy.Remote.self, from: Data(
            #"{"projects":[{"id":"p","name":"other"}],"sections":[],"items":[]}"#.utf8))
        copy.adopt(remote, for: data, today: today)
        XCTAssertEqual(copy.commands(for: data, today: today).map(\.type), ["section_add"])
    }
}
