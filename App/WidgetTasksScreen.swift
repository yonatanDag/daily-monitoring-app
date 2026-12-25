import SwiftUI

/// Chooses what the widget shows.
struct WidgetTasksScreen: View {
    /// Inside the settings there is a back button already.
    var isPushed = false
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !isPushed {
                    HStack {
                        Text("מה יופיע בווידג'ט")
                            .font(.title.weight(.heavy))
                            .foregroundStyle(Color.mainText)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Chip(text: "סיום", isSelected: true) { dismiss() }
                    }
                    .padding(.top, 24)
                }
                Picker("מה להציג", selection: mode) {
                    Text("אוטומטי").tag(WidgetMode.automatic)
                    Text("אני בוחר").tag(WidgetMode.chosen)
                }
                .pickerStyle(.segmented)
                .controlSize(.large)

                Text(explanation)
                    .font(.subheadline)
                    .foregroundStyle(Color.secondText)

                if mode.wrappedValue == .chosen, !model.tasksForWidget.isEmpty {
                    SheetCard { ForEach(model.tasksForWidget) { row($0) } }
                }
            }
            .padding(20)
        }
        .background(Color.sheet)
        .navigationTitle(isPushed ? "מה יופיע בווידג'ט" : "")
        .navigationBarTitleDisplayMode(.inline)
        .presentationBackground(Color.sheet)
    }

    private var mode: Binding<WidgetMode> {
        Binding { model.data.widgetMode ?? .automatic } set: { new in
            model.update { $0.widgetMode = new }
        }
    }

    private var explanation: String {
        guard mode.wrappedValue == .chosen else { return "הווידג'ט מציג את המשימות הבאות של השבוע, לפי הסדר." }
        let count = model.openTasks.count { $0.widgetOrder != nil }
        let chosen = switch count {
        case 0: "עוד לא נבחרו משימות."
        case 1: "נבחרה משימה אחת."
        default: "נבחרו \(count) משימות."
        }
        return "\(chosen) משימה שבוצעה יוצאת לבד."
    }

    private func row(_ task: TaskItem) -> some View {
        let isChosen = task.widgetOrder != nil
        return Button { model.update { $0.setInWidget(task.id, !isChosen) } } label: {
            HStack(spacing: 14) {
                Image(systemName: isChosen ? "checkmark.square.fill" : "square")
                    .font(.title2)
                    .foregroundStyle(isChosen ? Color.accent : Color.secondText)
                VStack(alignment: .leading, spacing: 1) {
                    Text(task.title).font(.body.weight(.medium)).foregroundStyle(Color.mainText)
                    Text(model.listName(task.listID)).font(.footnote).foregroundStyle(Color.secondText)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let when = HebrewText.when(task, today: model.today) {
                    Text(when).font(.subheadline).foregroundStyle(Color.secondText)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
