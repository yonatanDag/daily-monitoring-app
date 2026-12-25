import AppIntents

/// Runs in the widget's own process, without opening the app.
/// WidgetKit reloads the widget when `perform()` returns.
struct FinishTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "סימון משימה כבוצעה"
    static let isDiscoverable = false

    @Parameter(title: "משימה")
    var taskID: String

    /// The date the widget showed, so a second tap cannot finish the next date of a repeating task.
    @Parameter(title: "מועד")
    var schedule: String

    init() {}

    init(_ task: TaskItem) {
        taskID = task.id
        schedule = task.schedule.key
    }

    func perform() async throws -> some IntentResult {
        let expected = Schedule(key: schedule)
        let data = try TaskStore.current().update { $0.finish(taskID, today: Day(.now), expected: expected) }
        await Reminders.sync(data, asks: false)
        return .result()
    }
}
