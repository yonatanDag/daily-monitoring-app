// Stands in for what only Apple's systems have, so that the tests of `Shared` run on Linux. It is not in the app.
@_exported import FoundationNetworking

import Foundation

enum ListColor {
    static let count = 7
}

final class NSFileCoordinator {
    enum Option { case forMerging }

    func coordinate(writingItemAt url: URL, options: Option, error: inout NSError?, byAccessor work: (URL) -> Void) { work(url) }
}

extension URL {
    static var applicationSupportDirectory: URL { FileManager.default.temporaryDirectory }
}

extension FileManager {
    func containerURL(forSecurityApplicationGroupIdentifier: String) -> URL? { nil }
}
