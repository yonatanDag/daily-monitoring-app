import SwiftUI

/// Picks unplanned tasks from the lists into the week on the screen.
struct PlanWeekSheet: View {
    @State private var picked: Set<String> = []
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetFrame(action: "הוספה לשבוע", isEnabled: !picked.isEmpty, onAction: add) {
            Text("מה לקדם?")
                .font(.title2.weight(.heavy))
                .foregroundStyle(Color.mainText)
            ForEach(model.visibleLists, id: \.self) { id in
                let tasks = model.open(inList: id).filter { $0.schedule == .unplanned }
                if !tasks.isEmpty {
                    Text(model.listName(id))
                        .font(.callout.weight(.bold))
                        .foregroundStyle(model.data.color(ofList: id))
                    SheetCard { ForEach(tasks) { row($0) } }
                }
            }
        }
    }

    private func row(_ task: TaskItem) -> some View {
        let isPicked = picked.contains(task.id)
        return Button { picked.formSymmetricDifference([task.id]) } label: {
            HStack(spacing: 14) {
                Image(systemName: isPicked ? "checkmark.square.fill" : "square")
                    .font(.title2)
                    .foregroundStyle(isPicked ? Color.accent : Color.secondText)
                Text(task.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.mainText)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private func add() {
        let week = Schedule.week(max(model.week, model.today.weekStart))
        if model.update({ data in for id in picked { data.reschedule(id, to: week) } }) { dismiss() }
    }
}
