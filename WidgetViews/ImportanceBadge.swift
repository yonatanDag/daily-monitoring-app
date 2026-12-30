import SwiftUI

extension Importance {
    static func color(_ value: Int) -> Color {
        switch value {
        case 5...: .delete
        case 4: ListColor.color(3)
        default: .secondText
        }
    }
}

/// The number at the end of a row.
struct ImportanceBadge: View {
    /// nil when nothing was chosen yet.
    let value: Int?

    init(value: Int?) {
        self.value = value
    }

    init(_ task: TaskItem, today: Day) {
        value = task.importance == nil ? nil : task.importance(on: today)
    }

    private var color: Color { value.map(Importance.color) ?? .secondText }

    var body: some View {
        Text(value.map(String.init) ?? "?")
            .font(.footnote.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(color, lineWidth: 1.5) }
            .accessibilityLabel(value.map { "חשיבות \($0)" } ?? "בלי חשיבות")
    }
}
