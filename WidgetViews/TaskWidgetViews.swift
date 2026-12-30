import SwiftUI
import WidgetKit

/// Everything a widget needs for drawing. The app draws the same views for the screenshots of the build.
struct WidgetState {
    var data = AppData()
    var today: Day
    var content: WidgetContent
    var problem: String?

    var message: String? {
        if let problem { return problem }
        if content.left > 0 { return nil }
        if content.total > 0 { return "הכול בוצע" }
        if content.isNothingChosen { return "לא נבחרו משימות. בוחרים באפליקציה." }
        return content.waitingCount > 0 ? "אין מה לעשות עכשיו" : "אין משימות"
    }
}

/// A tap on a circle finishes the task. A tap on a task opens it in the app, and anywhere else opens the app.
struct TaskWidgetView: View {
    let state: WidgetState
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .systemSmall: SmallView(state: state)
        case .systemLarge: LargeView(state: state)
        case .accessoryCircular: CircularView(state: state)
        case .accessoryRectangular: RectangularView(state: state)
        case .accessoryInline: InlineView(state: state)
        default: MediumView(state: state)
        }
    }
}

// MARK: Home Screen

private struct SmallView: View {
    let state: WidgetState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Weekday(day: state.today)
                Spacer(minLength: 4)
                if state.content.left > 0 {
                    Text(HebrewText.left(state.content.left))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Color.secondText)
                }
            }
            DayNumber(day: state.today)
            Spacer(minLength: 0)
            if let message = state.message {
                Message(text: message)
            } else if let task = state.content.next {
                HStack(spacing: 0) {
                    FinishButton(task: task, color: state.data.color(ofList: task.listID), size: 26)
                        .frame(width: 44, height: 56)
                        .padding(.leading, -9)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(task.title)
                            .font(.rowTitle)
                            .foregroundStyle(Color.mainText)
                            .lineLimit(3)
                        HStack(spacing: 6) {
                            When(task: task, today: state.today)
                            ImportanceBadge(task, today: state.today)
                        }
                    }
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // The whole small widget is one link, to the task it shows.
        .widgetURL(state.content.next.flatMap { TaskLink.url($0.id) })
    }
}

private struct MediumView: View {
    let state: WidgetState

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                Weekday(day: state.today)
                DayNumber(day: state.today)
                Spacer(minLength: 0)
                if state.problem == nil {
                    Text(HebrewText.left(state.content.left))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Color.mainText)
                    ProgressBar(share: state.content.share).padding(.top, 5)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.vertical, 6)
            .frame(width: 66, alignment: .leading)

            Rows(state: state, count: 4, height: 36)
        }
        .padding(.vertical, -6)
    }
}

private struct LargeView: View {
    let state: WidgetState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(state.content.title)
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(Color.mainText)
                Spacer()
                if state.content.left > 0 {
                    Text(HebrewText.left(state.content.left))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.secondText)
                }
                if let url = TaskLink.add {
                    Link(destination: url) {
                        // The plus is a hole in the circle, so it also shows when the Home Screen is tinted.
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(Color.accent)
                            .frame(width: 32, height: 32)
                            .widgetAccentable()
                            // A wider place to tap, up to the corner.
                            .padding([.top, .horizontal], 8)
                            .contentShape(.rect)
                    }
                    .padding([.top, .horizontal], -8)
                    .accessibilityLabel("משימה חדשה")
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 8)
            Rows(state: state, count: 8, height: 38)
        }
    }
}

/// Rows keep their height, and missing ones leave their place empty.
private struct Rows: View {
    let state: WidgetState
    let count: Int
    let height: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let message = state.message, state.problem != nil || state.content.waiting.isEmpty {
                Message(text: message).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ForEach(state.content.rows(count)) { item in
                    switch item {
                    case .task(let task): row(task)
                    case .waiting(let task): waitingRow(task)
                    }
                }
                Spacer(minLength: 0)
            }
            // The automatic widget has rows for them. The others only say how many, in a place that no task needs.
            if state.problem == nil, state.content.waiting.isEmpty, state.content.waitingCount > 0, state.content.left < count { waiting }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// An hourglass and not a circle, so it does not look like something to do. A tap opens the task.
    @ViewBuilder private func waitingRow(_ task: TaskItem) -> some View {
        let row = HStack(spacing: 0) {
            Image(systemName: "hourglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.waiting)
                .widgetAccentable()
                .frame(width: 44)
                .accessibilityLabel("מחכה לתשובה")
            HStack(spacing: 6) {
                Text(task.title)
                    .font(.rowTitle)
                    .foregroundStyle(Color.mainText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let waiting = task.waiting {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(Waiting.daysText(waiting.days(on: state.today)))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(state.data.isLong(task, today: state.today) ? Color.waiting : Color.secondText)
                        if let from = waiting.from {
                            Text(from).font(.caption2).foregroundStyle(Color.secondText)
                        }
                    }
                    .lineLimit(1)
                    .frame(maxWidth: 84, alignment: .trailing)
                    .layoutPriority(1)
                }
            }
        }
        .frame(height: height)
        .contentShape(.rect)
        if let url = TaskLink.url(task.id) { Link(destination: url) { row } } else { row }
    }

    @ViewBuilder private var waiting: some View {
        let label = Label(HebrewText.waiting(state.content.waitingCount), systemImage: "hourglass")
            .font(.footnote.weight(.medium))
            .foregroundStyle(Color.secondText)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .contentShape(.rect)
        if let url = TaskLink.waiting { Link(destination: url) { label } } else { label }
    }

    private func row(_ task: TaskItem) -> some View {
        HStack(spacing: 0) {
            FinishButton(task: task, color: state.data.color(ofList: task.listID), size: 24)
                .frame(width: 44)
            if let url = TaskLink.url(task.id) {
                Link(destination: url) { text(task) }
            } else {
                text(task)
            }
        }
        .frame(height: height)
    }

    private func text(_ task: TaskItem) -> some View {
        HStack(spacing: 6) {
            Text(task.title)
                .font(.rowTitle)
                .foregroundStyle(Color.mainText)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                // A link centers its lines.
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            When(task: task, today: state.today).lineLimit(1).layoutPriority(1)
            ImportanceBadge(task, today: state.today).layoutPriority(1)
        }
        .frame(maxHeight: .infinity)
        .contentShape(.rect)
    }
}

extension Font {
    /// Small and tight, so that two lines of a long name fit in one row.
    fileprivate static let rowTitle = Font.footnote.weight(.medium).leading(.tight)
}

private struct ProgressBar: View {
    let share: Double

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.ringTrack)
                Capsule().fill(Color.accent).frame(width: space.size.width * share).widgetAccentable()
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

private struct FinishButton: View {
    let task: TaskItem
    let color: Color
    let size: Double

    var body: some View {
        Button(intent: FinishTaskIntent(task)) {
            DoneCircle(isDone: false, color: color, size: size)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("סימון כבוצע: \(task.title)")
    }
}

private struct Weekday: View {
    let day: Day

    var body: some View {
        Text(HebrewText.weekday(day))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.accent)
            .widgetAccentable()
    }
}

private struct DayNumber: View {
    let day: Day

    var body: some View {
        Text(String(day.parts.day))
            .font(.system(size: 42, weight: .bold))
            .foregroundStyle(Color.mainText)
    }
}

private struct When: View {
    let task: TaskItem
    let today: Day

    var body: some View {
        if let when = HebrewText.when(task, today: today) {
            Text(when)
                .font(.footnote.weight(.medium))
                .foregroundStyle(task.isNow(today) ? Color.accent : Color.secondText)
        }
    }
}

private struct Message: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.secondText)
            .lineLimit(3)
    }
}

// MARK: Lock Screen

struct LockScreenRing: View {
    let share: Double

    var body: some View {
        ZStack {
            AccessoryWidgetBackground().clipShape(.circle)
            Circle().inset(by: 3).stroke(.primary.opacity(0.3), lineWidth: 6)
            Circle().inset(by: 3).trim(from: 0, to: share)
                .stroke(.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                // Right to left turns the rotation around, and then the ring would start at the bottom.
                .environment(\.layoutDirection, .leftToRight)
                .widgetAccentable()
        }
    }
}

private struct CircularView: View {
    let state: WidgetState

    var body: some View {
        ZStack {
            LockScreenRing(share: state.content.share)
            if state.problem != nil {
                Image(systemName: "exclamationmark")
            } else if state.content.left == 0 {
                Image(systemName: "checkmark").font(.title3.weight(.bold))
            } else {
                Text("\(state.content.left)").font(.title2.weight(.bold)).minimumScaleFactor(0.6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.message ?? HebrewText.left(state.content.left))
    }
}

/// The next task, as much of its name as fits, on a plate that keeps it readable on a photo.
private struct RectangularView: View {
    let state: WidgetState

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let message = state.message {
                Text(message).font(.system(size: 15, weight: .semibold))
            } else if let task = state.content.next {
                Text(task.title)
                    .font(.system(size: 14, weight: .semibold).leading(.tight))
                    .lineLimit(2)
                    // Without this the second line can be cut off although there is place for it.
                    .fixedSize(horizontal: false, vertical: true)
                    .widgetAccentable()
                Text(details(task))
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .opacity(0.8)
            }
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background { AccessoryWidgetBackground().clipShape(.rect(cornerRadius: 14)) }
        .widgetURL(state.content.next.flatMap { TaskLink.url($0.id) })
    }

    /// "18:30, חשיבות 5, ועוד 22"
    private func details(_ task: TaskItem) -> String {
        var parts: [String] = []
        if let when = HebrewText.when(task, today: state.today) { parts.append(when) }
        if task.importance != nil { parts.append("חשיבות \(task.importance(on: state.today))") }
        if state.content.left > 1 { parts.append("ועוד \(state.content.left - 1)") }
        return parts.joined(separator: ", ")
    }
}

private struct InlineView: View {
    let state: WidgetState

    var body: some View {
        Text(state.message ?? "\(HebrewText.left(state.content.left)), \(state.content.title)")
    }
}
