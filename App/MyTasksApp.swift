import BackgroundTasks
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
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) { [model] in
            await BackgroundRefresh.plan(model)
            await model.refresh()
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

/// Asks iOS to open the app for a moment in the background. When that happens, and whether, iOS decides.
@MainActor
enum BackgroundRefresh {
    nonisolated static let id = "com.hamesimot.tasks.refresh"

    static func plan(_ model: AppModel) {
        guard model.todoist.isOn else { return }
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = .now.addingTimeInterval(30 * 60)
        // Not possible in the simulator, or when the person turned it off. The next opening reads anyway.
        try? BGTaskScheduler.shared.submit(request)
    }
}
