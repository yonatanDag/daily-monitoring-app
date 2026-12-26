import SwiftUI
import UserNotifications

@main
struct MyTasksApp: App {
    @State private var model: AppModel
    private let reminderTaps: ReminderTaps

    init() {
        let model = AppModel.launch()
        _model = State(initialValue: model)
        reminderTaps = ReminderTaps(model: model)
        // Set before the launch ends, or a tap that started the app is lost.
        UNUserNotificationCenter.current().delegate = reminderTaps
        Reminders.registerAnswers()
    }

    var body: some Scene {
        WindowGroup {
            content
                .environment(model)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "he_IL"))
                .environment(\.calendar, .gregorianHere)
                .tint(Color.accent)
        }
    }

    @ViewBuilder private var content: some View {
        #if DEBUG
        if Demo.showsWidgets { DemoWidgets() } else { RootView() }
        #else
        RootView()
        #endif
    }
}
