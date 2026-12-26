import Foundation

/// Saves the tasks by itself into a folder that the person chose once, such as one in iCloud Drive.
/// There is one file for each day of the week, so a week can be looked back on and nothing piles up.
enum AutoBackup {
    private static let key = "backupFolder"

    static var isOn: Bool { UserDefaults.standard.data(forKey: key) != nil }

    /// The name of the folder, or nil when it is off or cannot be found any more.
    static var folderName: String? { try? savedFolder().lastPathComponent }

    static func choose(_ folder: URL) throws {
        let isOpen = folder.startAccessingSecurityScopedResource()
        defer { if isOpen { folder.stopAccessingSecurityScopedResource() } }
        UserDefaults.standard.set(try folder.bookmarkData(), forKey: key)
    }

    static func turnOff() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    static func fileName(_ day: Day) -> String { "Tasks \(day.weekday + 1) \(HebrewText.weekday(day)).json" }

    static func save(_ data: AppData, on day: Day) throws {
        let folder = try savedFolder()
        let isOpen = folder.startAccessingSecurityScopedResource()
        defer { if isOpen { folder.stopAccessingSecurityScopedResource() } }
        let content = try TaskStore.encode(data)
        var problem: NSError?
        var result = Result<Void, Error>.failure(CocoaError(.fileWriteUnknown))
        NSFileCoordinator().coordinate(
            writingItemAt: folder.appending(path: fileName(day)), options: .forReplacing, error: &problem
        ) { file in
            result = Result { try content.write(to: file, options: .atomic) }
        }
        if let problem { throw problem }
        try result.get()
    }

    private static func savedFolder() throws -> URL {
        guard let bookmark = UserDefaults.standard.data(forKey: key) else { throw CocoaError(.fileNoSuchFile) }
        var isStale = false
        let url = try URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isStale)
        if isStale { try? choose(url) }
        return url
    }
}
