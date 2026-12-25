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
        .description("סימון משימות בלי לפתוח את האפליקציה")
        .supportedFamilies([.systemMedium])
    }
}

struct TaskEntry: TimelineEntry {
    let date: Date
    var data = AppData()
    var problem: String?

    var today: Day { Day(date) }
    var plan: WeekPlan { WeekPlan(tasks: data.tasks, week: today.weekStart, today: today) }

    /// Invented tasks for the widget gallery.
    static func sample(_ date: Date) -> TaskEntry {
        let today = Day(date)
        return TaskEntry(date: date, data: AppData(tasks: [
            TaskItem(title: "להשקות את העציצים", schedule: .day(today), time: ClockTime(hour: 18, minute: 0)),
            TaskItem(title: "לקרוא פרק בספר", schedule: .week(today.weekStart)),
        ]))
    }
}

struct TaskProvider: TimelineProvider {
    func placeholder(in context: Context) -> TaskEntry {
        .sample(.now)
    }

    func getSnapshot(in context: Context, completion: @escaping (TaskEntry) -> Void) {
        completion(context.isPreview ? .sample(.now) : entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TaskEntry>) -> Void) {
        let now = entry(at: .now)
        let calendar = Calendar.gregorianHere
        var entries = [now]
        // At midnight the date changes, and with it what belongs to today.
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now.date)) {
            entries.append(TaskEntry(date: midnight, data: now.data, problem: now.problem))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> TaskEntry {
        let store = TaskStore.current()
        guard store.isShared else { return TaskEntry(date: date, problem: "אין אחסון משותף עם האפליקציה") }
        do {
            return TaskEntry(date: date, data: try store.load())
        } catch {
            return TaskEntry(date: date, problem: "לא ניתן לקרוא את המשימות")
        }
    }
}

/// A tap on a circle finishes the task. A tap on a task opens it in the app, and anywhere else opens the app.
struct MediumWidgetView: View {
    let entry: TaskEntry

    var body: some View {
        let plan = entry.plan
        HStack(alignment: .top, spacing: 4) {
            summary(plan)
            VStack(alignment: .leading, spacing: 0) {
                if let problem = entry.problem {
                    message(problem)
                } else if plan.left == 0 {
                    message(plan.total == 0 ? "השבוע עוד ריק" : "הכול בוצע")
                } else {
                    ForEach(plan.open.prefix(4)) { row($0) }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .padding(.vertical, -6)
    }

    private func summary(_ plan: WeekPlan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(HebrewText.weekday(entry.today))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accent)
            Text(String(entry.today.parts.day))
                .font(.system(size: 42, weight: .bold))
                .foregroundStyle(Color.mainText)
            Spacer(minLength: 0)
            if entry.problem == nil {
                Text(HebrewText.left(plan.left))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.mainText)
                ProgressView(value: plan.share)
                    .tint(Color.accent)
                    .accessibilityHidden(true)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.vertical, 6)
        .frame(width: 66, alignment: .leading)
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.secondText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ task: TaskItem) -> some View {
        HStack(spacing: 0) {
            Button(intent: FinishTaskIntent(task)) {
                DoneCircle(isDone: false, color: entry.data.color(ofList: task.listID), size: 24)
                    .frame(width: 44)
                    .frame(maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("סימון כבוצע: \(task.title)")

            if let url = TaskLink.url(task.id) {
                Link(destination: url) { text(task) }
            } else {
                text(task)
            }
        }
        .frame(height: 36)
    }

    private func text(_ task: TaskItem) -> some View {
        HStack(spacing: 6) {
            Text(task.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.mainText)
            Spacer(minLength: 0)
            if let when = HebrewText.when(task, today: entry.today) {
                Text(when)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(task.isNow(entry.today) ? Color.accent : Color.secondText)
                    .layoutPriority(1)
            }
        }
        .lineLimit(1)
        .frame(maxHeight: .infinity)
        .contentShape(.rect)
    }
}
