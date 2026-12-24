import XCTest

final class TaskStoreTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    func testStartsWithTheOpenSample() throws {
        XCTAssertEqual(try TaskStore(folder: folder).load(), .sample)
    }

    func testBothSidesSeeEachOthersChanges() throws {
        let app = TaskStore(folder: folder)
        let widget = TaskStore(folder: folder)

        try widget.setDone(true, by: .widget)
        XCTAssertTrue(try app.load().isDone)
        XCTAssertEqual(try app.load().changedBy, .widget)

        try app.setDone(false, by: .app)
        XCTAssertFalse(try widget.load().isDone)
        XCTAssertEqual(try widget.load().changedBy, .app)
    }

    func testRepeatingTheSameStateChangesNothing() throws {
        let store = TaskStore(folder: folder)
        let first = try store.setDone(true, by: .widget)
        XCTAssertEqual(try store.setDone(true, by: .app), first)
    }

    func testDamagedFileIsReportedAndNotOverwritten() throws {
        let file = folder.appending(path: "task.json")
        try Data("damaged".utf8).write(to: file)
        let store = TaskStore(folder: folder)
        XCTAssertThrowsError(try store.load())
        XCTAssertThrowsError(try store.setDone(true, by: .app))
        XCTAssertEqual(try Data(contentsOf: file), Data("damaged".utf8))
    }
}
