import SwiftUI

struct ListEditor: View {
    enum Target: Identifiable {
        case new
        case existing(TaskList)

        var id: String {
            switch self {
            case .new: ""
            case .existing(let list): list.id
            }
        }
    }

    let target: Target
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = 0
    @FocusState private var isFocused: Bool

    var body: some View {
        SheetFrame(action: "שמירה", isEnabled: !cleanName.isEmpty, onAction: save) {
            TextField("שם הרשימה", text: $name)
                .font(.title3.weight(.semibold))
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit { if !cleanName.isEmpty { save() } }
                .padding(18)
                .background(Color.sheetCard, in: .rect(cornerRadius: 22))
            HStack(spacing: 0) {
                ForEach(0..<ListColor.count, id: \.self) { index in
                    Button { color = index } label: {
                        ZStack {
                            Circle().fill(ListColor.color(index)).frame(width: 34, height: 34)
                            if color == index {
                                Circle().strokeBorder(Color.mainText, lineWidth: 2.5).frame(width: 44, height: 44)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ListColor.names[index])
                    .accessibilityAddTraits(color == index ? .isSelected : [])
                }
            }
        }
        .presentationDetents([.medium])
        .onAppear {
            switch target {
            case .new: color = model.data.nextColor
            case .existing(let list): (name, color) = (list.name, list.color)
            }
            isFocused = true
        }
    }

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() {
        let saved = model.update { data in
            switch target {
            case .new:
                data.lists.append(TaskList(name: cleanName, color: color))
            case .existing(let list):
                guard let index = data.lists.firstIndex(where: { $0.id == list.id }) else { return }
                data.lists[index].name = cleanName
                data.lists[index].color = color
            }
        }
        if saved { dismiss() }
    }
}
