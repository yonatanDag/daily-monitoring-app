import Foundation

/// Links from the widget into the app. They never leave the phone.
enum TaskLink {
    static let scheme = "hamesimot"

    static func url(_ taskID: String) -> URL? {
        var parts = URLComponents()
        parts.scheme = scheme
        parts.host = "task"
        parts.queryItems = [URLQueryItem(name: "id", value: taskID)]
        return parts.url
    }

    /// Opens the sheet for a new task.
    static let add = URL(string: "\(scheme)://add")

    static func isAdd(_ url: URL) -> Bool { url.scheme == scheme && url.host() == "add" }

    /// Opens what waits for an answer.
    static let waiting = URL(string: "\(scheme)://waiting")

    static func isWaiting(_ url: URL) -> Bool { url.scheme == scheme && url.host() == "waiting" }

    static func taskID(_ url: URL) -> String? {
        guard url.scheme == scheme, url.host() == "task" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value
    }
}
