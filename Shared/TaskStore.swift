import Foundation

struct TaskItem: Codable, Equatable, Sendable {
    enum Writer: String, Codable, Sendable { case app, widget }

    let id: String
    let title: String
    var isDone = false
    var changedAt: Date?
    var changedBy: Writer?

    /// The one invented task of milestone 0.
    static let sample = TaskItem(id: "sample", title: "לקרוא את ה-README עד 10:00")
}

/// One task in one file. The app and the widget are separate processes, so every access is coordinated.
struct TaskStore: Sendable {
    let folder: URL
    /// The group behind `folder`, or nil when the folder is private to this process.
    let group: AppGroup?

    private var file: URL { folder.appending(path: "task.json") }

    init(folder: URL, group: AppGroup? = nil) {
        self.folder = folder
        self.group = group
    }

    static func current() -> TaskStore {
        if let group = AppGroup.granted() {
            return TaskStore(folder: group.container, group: group)
        }
        return TaskStore(folder: .applicationSupportDirectory)
    }

    func load() throws -> TaskItem {
        try coordinated { file in try read(file) }
    }

    /// Takes the wanted state and not "toggle", so a tap on an outdated widget cannot flip it back.
    @discardableResult
    func setDone(_ isDone: Bool, by writer: TaskItem.Writer, at date: Date = .now) throws -> TaskItem {
        try coordinated { file in
            var task = try read(file)
            guard task.isDone != isDone else { return task }
            task.isDone = isDone
            task.changedAt = date
            task.changedBy = writer
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(task).write(to: file, options: .atomic)
            return task
        }
    }

    private func read(_ file: URL) throws -> TaskItem {
        do {
            return try JSONDecoder().decode(TaskItem.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return .sample
        }
    }

    private func coordinated<T>(_ body: (URL) throws -> T) throws -> T {
        var coordinationError: NSError?
        var result: Result<T, Error>?
        NSFileCoordinator().coordinate(writingItemAt: file, options: .forMerging, error: &coordinationError) { url in
            result = Result { try body(url) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }
}
