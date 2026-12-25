import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The most important tasks across the whole Lock Screen. A widget there cannot be wider than half of the screen,
/// so this is a Live Activity. iOS ends it after 8 hours, and every opening of the app starts a new one.
struct LockScreenAttributes: ActivityAttributes {
    struct Row: Codable, Hashable, Identifiable, Sendable {
        let id: String
        let title: String
        let when: String?
        let importance: Int?
        let color: Int?
        let schedule: String
    }

    struct ContentState: Codable, Hashable, Sendable {
        static let rowCount = 4
        let rows: [Row]
        let left: Int

        init(data: AppData, today: Day) {
            let content = WidgetContent(data: data, today: today, order: .byImportance)
            left = content.left
            rows = content.tasks.prefix(Self.rowCount).map { task in
                Row(
                    // iOS refuses more than 4 KB in all.
                    id: task.id, title: String(task.title.prefix(120)), when: HebrewText.when(task, today: today),
                    importance: task.importance == nil ? nil : task.importance(on: today),
                    color: data.list(task.listID)?.color, schedule: task.schedule.key)
            }
        }
    }

    let startedAt: Date
}

enum LockScreen {
    private static let key = "lockScreen"

    /// Saved in the app only. The widget's process does not know it.
    static var isOn: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// Call only in the app's process.
    /// - Parameter canStart: iOS lets an app start an activity only while it is open, or from an intent.
    /// - Returns: false when there is something to show and it could not be shown.
    @discardableResult
    static func sync(_ data: AppData, today: Day, canStart: Bool) async -> Bool {
        let activities = Activity<LockScreenAttributes>.activities
        let state = LockScreenAttributes.ContentState(data: data, today: today)
        guard isOn, !state.rows.isEmpty else {
            for activity in activities { await activity.end(nil, dismissalPolicy: .immediate) }
            return true
        }
        let content = ActivityContent(state: state, staleDate: nil)
        let current = activities.first { $0.activityState == .active || $0.activityState == .stale }
        let isFresh = current.map { Date.now.timeIntervalSince($0.attributes.startedAt) < 3600 } ?? false
        var kept = current?.id
        if canStart, !isFresh,
           let new = try? Activity.request(attributes: LockScreenAttributes(startedAt: .now), content: content, pushType: nil) {
            kept = new.id
        } else {
            await current?.update(content)
        }
        for activity in activities where activity.id != kept { await activity.end(nil, dismissalPolicy: .immediate) }
        return kept != nil
    }
}

/// A tick on the Lock Screen. This kind of intent runs in the app's process, which alone may update the activity.
struct FinishOnLockScreenIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "סימון משימה במסך הנעילה"
    static let isDiscoverable = false

    @Parameter(title: "משימה")
    var taskID: String

    @Parameter(title: "מועד")
    var schedule: String

    init() {}

    init(_ row: LockScreenAttributes.Row) {
        taskID = row.id
        schedule = row.schedule
    }

    func perform() async throws -> some IntentResult {
        let today = Day(.now)
        let expected = Schedule(key: schedule)
        let data = try TaskStore.current().update { $0.finish(taskID, today: today, expected: expected) }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.tasks)
        await LockScreen.sync(data, today: today, canStart: false)
        await Reminders.sync(data, asks: false)
        return .result()
    }
}

/// Always light text on a dark plate, so it is readable on every photo.
struct LockScreenRows: View {
    let rows: [LockScreenAttributes.Row]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                HStack(spacing: 0) {
                    Button(intent: FinishOnLockScreenIntent(row)) {
                        DoneCircle(isDone: false, color: row.color.map(ListColor.color) ?? ListColor.general, size: 23)
                            .frame(width: 50, height: 35)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("סימון כבוצע: \(row.title)")
                    if let url = TaskLink.url(row.id) {
                        Link(destination: url) { text(row) }
                    }
                }
                .frame(height: 35)
            }
        }
        // iOS cuts everything above 160 points.
        .padding(.vertical, 9)
        .padding(.trailing, 16)
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.locale, Locale(identifier: "he_IL"))
        .dynamicTypeSize(.large)
    }

    private func text(_ row: LockScreenAttributes.Row) -> some View {
        HStack(spacing: 8) {
            Text(row.title)
                .font(.footnote.weight(.semibold).leading(.tight))
                .foregroundStyle(Color.mainText)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let when = row.when {
                Text(when)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.secondText)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            ImportanceBadge(value: row.importance).layoutPriority(1)
        }
        .frame(maxHeight: .infinity)
        .contentShape(.rect)
    }
}
