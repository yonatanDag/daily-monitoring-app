import SwiftUI
import WidgetKit

@main
struct TasksWidgetBundle: WidgetBundle {
    var body: some Widget {
        TasksWidget()
        LockScreenWidget()
        RenewalWidget()
    }
}

struct TasksWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.tasks, intent: WidgetSettingsIntent.self, provider: TaskProvider()) { entry in
            EntryView(entry: entry)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "he_IL"))
                .containerBackground(for: .widget) { WidgetBackground(look: entry.state.data.widgetLook) }
        }
        .configurationDisplayName("המשימות שלי")
        .description("סימון משימות בלי לפתוח את האפליקציה")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ])
    }
}

private struct EntryView: View {
    let entry: TaskEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        // On the Lock Screen and a tinted Home Screen iOS chooses the colors.
        TaskWidgetView(state: entry.state, family: family).look(mode == .fullColor ? entry.state.data.widgetLook : nil)
    }
}

struct TaskEntry: TimelineEntry {
    let date: Date
    let state: WidgetState

    init(date: Date, data: AppData, settings: WidgetSettingsIntent, problem: String? = nil) {
        self.date = date
        let today = Day(date)
        state = WidgetState(
            data: data,
            today: today,
            content: WidgetContent(
                data: data, today: today, show: settings.show.value, lists: settings.lists(in: data), order: settings.order.value),
            problem: problem)
    }

    /// Invented tasks for the widget gallery.
    static func sample() -> TaskEntry {
        let today = Day(.now)
        let data = AppData(tasks: [
            TaskItem(title: "להשקות את העציצים", schedule: .day(today), time: ClockTime(hour: 18, minute: 0), importance: 3),
            TaskItem(title: "לקרוא פרק בספר", schedule: .week(today.weekStart), importance: 2),
            TaskItem(title: "לסדר את המדפים", schedule: .week(today.weekStart), isDone: true, doneOn: today),
        ])
        return TaskEntry(date: .now, data: data, settings: WidgetSettingsIntent())
    }
}

struct TaskProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TaskEntry {
        .sample()
    }

    func snapshot(for settings: WidgetSettingsIntent, in context: Context) async -> TaskEntry {
        context.isPreview ? .sample() : entries(settings)[0]
    }

    func timeline(for settings: WidgetSettingsIntent, in context: Context) async -> Timeline<TaskEntry> {
        Timeline(entries: entries(settings), policy: .atEnd)
    }

    /// Now, and at midnight: the date changes then, and with it what belongs to today.
    private func entries(_ settings: WidgetSettingsIntent) -> [TaskEntry] {
        let store = TaskStore.current()
        var data = AppData()
        var problem: String?
        if store.isShared {
            do { data = try store.load() } catch { problem = "לא ניתן לקרוא את המשימות" }
        } else {
            problem = "אין אחסון משותף עם האפליקציה"
        }
        let calendar = Calendar.gregorianHere
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now))
        return [.now, midnight].compactMap(\.self).map {
            TaskEntry(date: $0, data: data, settings: settings, problem: problem)
        }
    }
}
