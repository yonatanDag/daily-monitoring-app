import Foundation

/// All tasks and lists in one file. The app and the widget are separate processes, so every access is coordinated.
struct TaskStore: Sendable {
    enum Problem: LocalizedError {
        case newerFile

        var errorDescription: String? { "המשימות נשמרו בגרסה חדשה יותר של האפליקציה." }
    }

    let folder: URL
    /// False when the folder is private to this process, so the app and the widget do not share it.
    let isShared: Bool

    private var file: URL { folder.appending(path: "tasks.json") }

    init(folder: URL, isShared: Bool = true) {
        self.folder = folder
        self.isShared = isShared
    }

    static func current() -> TaskStore {
        if let group = AppGroup.granted() {
            return TaskStore(folder: group.container)
        }
        return TaskStore(folder: .applicationSupportDirectory, isShared: false)
    }

    func load() throws -> AppData {
        try coordinated { file in try read(file) }
    }

    /// Reads the newest data, changes it and saves it, with no other process in between.
    /// A file that cannot be read is never overwritten.
    @discardableResult
    func update(_ change: (inout AppData) -> Void) throws -> AppData {
        try coordinated { file in
            let old = try read(file)
            var new = old
            change(&new)
            guard new != old else { return old }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(new).write(to: file, options: .atomic)
            return new
        }
    }

    private func read(_ file: URL) throws -> AppData {
        let content: Data
        do {
            content = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            return AppData()
        }
        struct Version: Decodable { let version: Int }
        guard try JSONDecoder().decode(Version.self, from: content).version <= AppData.currentVersion else {
            throw Problem.newerFile
        }
        return try JSONDecoder().decode(AppData.self, from: content)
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
