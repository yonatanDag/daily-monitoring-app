import SwiftUI

struct ScreenTitle: View {
    let title: String
    var subtitle: String?
    @ScaledMetric(relativeTo: .largeTitle) private var size = 38.0

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: size, weight: .heavy))
                .foregroundStyle(Color.mainText)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Color.secondText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.title3.weight(.bold))
            .foregroundStyle(Color.mainText)
            .textCase(nil)
            .listRowInsets(EdgeInsets(top: 6, leading: 4, bottom: 8, trailing: 4))
            .accessibilityAddTraits(.isHeader)
    }
}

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

extension View {
    /// A row that sits on the background, such as the title of a screen. Use it inside a `PlainSection`.
    func plainRow(top: Double = 0, bottom: Double = 0, sides: Double = 20) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: sides, bottom: bottom, trailing: sides))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    func taskList() -> some View {
        listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.screen)
            .environment(\.defaultMinListRowHeight, 1)
            .listSectionMargins(.horizontal, 20)
            .listSectionSpacing(14)
    }
}

/// Rows on the background, as wide as the screen.
/// The list cuts round corners out of every section, also one without a card. Here they fall on the margins
/// and on an empty last row, and not on the text.
struct PlainSection<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Section {
            content
            Color.clear.frame(height: 14).plainRow().accessibilityHidden(true)
        }
        .listSectionMargins(.horizontal, 0)
        .listSectionSpacing(0)
    }
}

struct CheckBox: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            if isOn {
                RoundedRectangle(cornerRadius: 8).fill(Color.accent)
                Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.onAccent)
            } else {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondText, lineWidth: 2)
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityHidden(true)
    }
}

struct Chip: View {
    let text: String
    let isSelected: Bool
    var fill = Color.sheetCard
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(isSelected ? Color.onAccent : Color.mainText)
                .padding(.horizontal, 17)
                .frame(minHeight: 44)
                .background(isSelected ? Color.accent : fill, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The big ring of the empty and all-done screens.
struct BigState: View {
    let symbol: String
    let ring: Color
    let mark: Color
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().strokeBorder(ring, lineWidth: 15)
                Image(systemName: symbol)
                    .font(.system(size: 70, weight: .bold))
                    .foregroundStyle(mark)
            }
            .frame(width: 165, height: 165)
            .padding(.bottom, 14)
            .accessibilityHidden(true)
            Text(title)
                .font(.title.weight(.heavy))
                .foregroundStyle(Color.mainText)
            Text(text)
                .font(.body)
                .foregroundStyle(Color.secondText)
                .frame(maxWidth: 290)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }
}
