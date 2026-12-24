import AppIntents

/// Runs in the widget's own process, without opening the app.
/// WidgetKit reloads the widget when `perform()` returns.
struct SetTaskDoneIntent: AppIntent {
    static let title: LocalizedStringResource = "סימון משימה"
    static let isDiscoverable = false

    @Parameter(title: "בוצע")
    var isDone: Bool

    init() {}

    init(isDone: Bool) {
        self.isDone = isDone
    }

    func perform() async throws -> some IntentResult {
        try TaskStore.current().setDone(isDone, by: .widget)
        return .result()
    }
}
