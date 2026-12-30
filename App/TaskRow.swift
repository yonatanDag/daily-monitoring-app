import SwiftUI

/// One task in a list: tap the circle to tick, anywhere else to open, or swipe.
struct TaskRow: View {
    let task: TaskItem
    var trailing: String?
    var isDone: Bool?
    var minHeight = 54.0
    /// A passed day of a repeating task. It can only be ticked, and the task itself is at a later date.
    var isMissed = false
    var onToggle: (() -> Void)?
    @Environment(AppModel.self) private var model
    @State private var taps = 0

    private var done: Bool { isDone ?? task.isDone }
    private var isAway: Bool { task.isAway(on: model.today) }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: toggle) {
                DoneCircle(isDone: done, color: model.data.color(ofList: task.listID), size: 26)
                    .frame(width: 54)
                    .frame(minHeight: max(minHeight, 44))
                    .contentShape(.rect)
            }
            .accessibilityLabel(done ? "ביטול הסימון: \(task.title)" : "סימון כבוצע: \(task.title)")

            Button { model.sheet = .task(task.id) } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(task.title)
                            .font(.body.weight(.medium))
                            .strikethrough(done)
                            .foregroundStyle(done ? Color.secondText : Color.mainText)
                            .lineLimit(3)
                        if !done, let waiting = task.waiting { WaitingDetails(waiting: waiting, today: model.today) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if !done, !isAway { ImportanceBadge(task, today: model.today) }
                    if isAway, !done, let waiting = task.waiting {
                        let isLong = model.data.isLong(task, today: model.today)
                        Text(Waiting.daysText(waiting.days(on: model.today)))
                            .font(.subheadline.weight(isLong ? .bold : .medium))
                            .foregroundStyle(isLong ? Color.waiting : Color.secondText)
                            .lineLimit(1)
                            .layoutPriority(1)
                            .accessibilityLabel("מחכה \(Waiting.daysText(waiting.days(on: model.today)))\(isLong ? ", הרבה זמן" : "")")
                    } else if let trailing {
                        Text(trailing)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(!done && !isMissed && task.isNow(model.today) ? Color.accent : Color.secondText)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: minHeight)
                .contentShape(.rect)
            }
            .accessibilityHint("פתיחת המשימה")
        }
        .buttonStyle(.borderless)
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 18))
        .listRowBackground(Color.card)
        .listRowSeparatorTint(Color.line)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .alignmentGuide(.listRowSeparatorTrailing) { $0.width + 18 }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button(done ? "לא בוצע" : "בוצע", systemImage: done ? "arrow.uturn.backward" : "checkmark", action: toggle)
                .tint(Color.accent)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if !done, !isAway, !isMissed {
                Button("מחר", systemImage: "calendar") { model.moveToTomorrow(task) }
                    .tint(Color.secondText)
            }
        }
        .contextMenu { if !done { menu } }
    }

    @ViewBuilder private var menu: some View {
        if isMissed {
            Button("בוצע", systemImage: "checkmark", action: toggle)
        } else if task.waiting == nil {
            Button("בוצע", systemImage: "checkmark", action: toggle)
            Button("מחכה לתשובה", systemImage: "hourglass") { model.startWaiting(task) }
            Button("מחר", systemImage: "calendar") { model.moveToTomorrow(task) }
        } else {
            Button("ענו לי", systemImage: "envelope.open") { model.gotAnswer(task) }
            Button("עוד לא ענו", systemImage: "calendar") { model.sheet = .check(task.id) }
            Button("פניתי שוב", systemImage: "arrow.clockwise") { model.askedAgain(task) }
            Button("הודעה לבדיקה", systemImage: "paperplane") { model.copyCheck([task]) }
            Button("בוצע", systemImage: "checkmark", action: toggle)
        }
    }

    private func toggle() {
        taps += 1
        if let onToggle { onToggle() } else { model.toggle(task) }
    }
}
