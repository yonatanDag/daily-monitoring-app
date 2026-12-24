import SwiftUI
import WidgetKit

@main
struct TasksWidgetBundle: WidgetBundle {
    var body: some Widget {
        TasksWidget()
    }
}

struct TasksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.tasks, provider: TaskProvider()) { entry in
            MediumWidgetView(entry: entry)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "he_IL"))
                .containerBackground(Color.card, for: .widget)
        }
        .configurationDisplayName("המשימות שלי")
        .description("סימון משימה בלי לפתוח את האפליקציה")
        .supportedFamilies([.systemMedium])
    }
}

struct TaskEntry: TimelineEntry {
    enum Problem { case notShared, unreadable }

    let date: Date
    var task = TaskItem.sample
    var problem: Problem?
}

struct TaskProvider: TimelineProvider {
    func placeholder(in context: Context) -> TaskEntry {
        TaskEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (TaskEntry) -> Void) {
        completion(context.isPreview ? TaskEntry(date: .now) : entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TaskEntry>) -> Void) {
        let now = entry(at: .now)
        let calendar = Calendar(identifier: .gregorian)
        var entries = [now]
        // The date in the widget changes at midnight.
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now.date)) {
            entries.append(TaskEntry(date: tomorrow, task: now.task, problem: now.problem))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> TaskEntry {
        let store = TaskStore.current()
        do {
            return TaskEntry(date: date, task: try store.load(), problem: store.group == nil ? .notShared : nil)
        } catch {
            return TaskEntry(date: date, problem: .unreadable)
        }
    }
}

/// A tap outside the circle opens the app. That is WidgetKit's default.
struct MediumWidgetView: View {
    let entry: TaskEntry

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(HebrewDate.weekday(entry.date))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accent)
                Text(HebrewDate.day(entry.date))
                    .font(.system(size: 42, weight: .bold))
                    .foregroundStyle(Color.mainText)
                Spacer(minLength: 0)
                Text(entry.task.isDone ? "הכול בוצע" : "נשארה 1")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.mainText)
                ProgressView(value: entry.task.isDone ? 1 : 0)
                    .tint(Color.accent)
                    .accessibilityHidden(true)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: 66, alignment: .leading)

            VStack(alignment: .leading, spacing: 0) {
                row
                Spacer(minLength: 0)
                if let problem = entry.problem {
                    Text(problem == .notShared ? "אין App Group: לא משותף עם האפליקציה" : "לא ניתן לקרוא את המשימה")
                        .font(.caption2)
                        .foregroundStyle(Color.secondText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var row: some View {
        HStack(spacing: 0) {
            Button(intent: SetTaskDoneIntent(isDone: !entry.task.isDone)) {
                DoneCircle(isDone: entry.task.isDone, size: 24)
                    .frame(width: 44, height: 39)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.task.isDone ? "ביטול הסימון: \(entry.task.title)" : "סימון כבוצע: \(entry.task.title)")

            Text(entry.task.title)
                .font(.subheadline.weight(.medium))
                .strikethrough(entry.task.isDone)
                .foregroundStyle(entry.task.isDone ? Color.secondText : Color.mainText)
                .lineLimit(1)
        }
        .frame(height: 39)
    }
}
