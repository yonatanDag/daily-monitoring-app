import AppIntents

/// For an automation in the Shortcuts app, such as every morning. Only an intent of this kind may start
/// a Live Activity while the app is closed.
struct ShowOnLockScreenIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "הצגת המשימות במסך הנעילה"
    static let description = IntentDescription("מציג את המשימות החשובות ברוחב מסך הנעילה")

    struct NotShown: Error, CustomLocalizedStringResourceConvertible {
        var localizedStringResource: LocalizedStringResource { "לא ניתן להציג את המשימות. אפשר לפתוח את האפליקציה במקום." }
    }

    func perform() async throws -> some IntentResult {
        LockScreen.isOn = true
        let data = try TaskStore.current().load()
        guard await LockScreen.sync(data, today: Day(.now), canStart: true) else { throw NotShown() }
        return .result()
    }
}
