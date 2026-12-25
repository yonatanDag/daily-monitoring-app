import SwiftUI

struct ScreenTitle: View {
    let title: String
    let subtitle: String
    @ScaledMetric(relativeTo: .largeTitle) private var size = 38.0

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: size, weight: .heavy))
                .foregroundStyle(Color.mainText)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(Color.secondText)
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
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One task in a list: tap the circle to tick, anywhere else to open, or swipe.
struct TaskRow: View {
    let task: TaskItem
    var trailing: String?
    var isDone: Bool?
    var minHeight = 54.0
    var onToggle: (() -> Void)?
    @Environment(AppModel.self) private var model
    @State private var taps = 0

    private var done: Bool { isDone ?? task.isDone }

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
                    Text(task.title)
                        .font(.body.weight(.medium))
                        .strikethrough(done)
                        .foregroundStyle(done ? Color.secondText : Color.mainText)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                    Spacer(minLength: 0)
                    if let trailing {
                        Text(trailing)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(!done && task.isNow(model.today) ? Color.accent : Color.secondText)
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
            if !done {
                Button("מחר", systemImage: "calendar") { model.moveToTomorrow(task) }
                    .tint(Color.secondText)
            }
        }
    }

    private func toggle() {
        taps += 1
        if let onToggle { onToggle() } else { model.toggle(task) }
    }
}

extension View {
    /// A row that sits on the background, such as the title of a screen.
    func plainRow(top: Double = 0, bottom: Double = 0) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0))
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
                    .font(.system(size: 62, weight: .bold))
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
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }
}
