import XCTest

final class TaskStoreTests: XCTestCase {
    private var folder: URL!
    private var file: URL { folder.appending(path: "tasks.json") }

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    func testStartsEmpty() throws {
        XCTAssertEqual(try TaskStore(folder: folder).load(), AppData())
    }

    func testEverythingSurvivesSaving() throws {
        let today = Day(year: 2026, month: 12, day: 24)
        let list = TaskList(name: "בית", color: 3)
        let task = TaskItem(
            title: "לקרוא את ה-README עד 10:00", note: "שורה\nועוד אחת", listID: list.id, schedule: .day(today),
            time: ClockTime(hour: 9, minute: 5), repeats: .weekly, steps: [Step(title: "א", isDone: true)],
            log: [today - 7], createdAt: Date(timeIntervalSinceReferenceDate: 800_000_000))
        let loose = TaskItem(title: "b", schedule: .week(today.weekStart), createdAt: Date(timeIntervalSinceReferenceDate: 1))
        let saved = try TaskStore(folder: folder).update { data in
            data.lists = [list]
            data.tasks = [task, loose]
        }
        XCTAssertEqual(saved.tasks, [task, loose])
        XCTAssertEqual(try TaskStore(folder: folder).load(), saved)
    }

    func testBackupComesBack() throws {
        let store = TaskStore(folder: folder)
        let saved = try store.update { $0.tasks = [TaskItem(id: "a", title: "a")] }
        let backup = try TaskStore.decode(TaskStore.encode(saved))
        try store.update { $0.tasks = [] }
        try store.replace(with: backup)
        XCTAssertEqual(try store.load(), saved)
        XCTAssertThrowsError(try TaskStore.decode(Data("{}".utf8)))
        XCTAssertThrowsError(try TaskStore.decode(Data(#"{"version":99}"#.utf8)))
    }

    func testReplacingKeepsAnUnreadableFile() throws {
        try Data("broken".utf8).write(to: file)
        let store = TaskStore(folder: folder)
        try store.replace(with: AppData())
        XCTAssertEqual(try store.load(), AppData())
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("tasks-unreadable") }
        XCTAssertEqual(kept.count, 1)
    }

    func testAppAndWidgetSeeEachOthersChanges() throws {
        let today = Day(year: 2026, month: 12, day: 24)
        let app = TaskStore(folder: folder)
        let widget = TaskStore(folder: folder)
        try app.update { $0.tasks = [TaskItem(id: "a", title: "a"), TaskItem(id: "b", title: "b")] }
        try widget.update { $0.finish("a", today: today) }
        try app.update { $0.finish("b", today: today) }
        XCTAssertEqual(try widget.load().tasks.map(\.isDone), [true, true])
    }

    func testDamagedFileIsReportedAndNotOverwritten() throws {
        try Data("damaged".utf8).write(to: file)
        XCTAssertThrowsError(try TaskStore(folder: folder).load())
        XCTAssertThrowsError(try TaskStore(folder: folder).update { $0.tasks = [TaskItem(title: "a")] })
        XCTAssertEqual(try Data(contentsOf: file), Data("damaged".utf8))
    }

    func testFileFromANewerAppIsNotOverwritten() throws {
        let newer = Data(#"{"version":99,"tasks":"something else"}"#.utf8)
        try newer.write(to: file)
        XCTAssertThrowsError(try TaskStore(folder: folder).update { $0.tasks = [TaskItem(title: "a")] }) {
            XCTAssertTrue($0 is TaskStore.Problem)
        }
        XCTAssertEqual(try Data(contentsOf: file), newer)
    }

    func testTaskLink() throws {
        let url = try XCTUnwrap(TaskLink.url("a b&c"))
        XCTAssertEqual(TaskLink.taskID(url), "a b&c")
        XCTAssertFalse(TaskLink.isAdd(url))
        let add = try XCTUnwrap(TaskLink.add)
        XCTAssertTrue(TaskLink.isAdd(add))
        XCTAssertNil(TaskLink.taskID(add))
        XCTAssertNil(TaskLink.taskID(try XCTUnwrap(URL(string: "https://task?id=a"))))
    }
}
