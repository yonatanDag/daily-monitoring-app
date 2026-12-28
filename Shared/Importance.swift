import SwiftUI

/// From 1 to 5, and 5 is the most important.
enum Importance {
    static let all = 1...5
    /// What a task without a choice counts as.
    static let regular = 3
    /// From here on a task without a day shows in the current week too.
    static let high = 4

    static func color(_ value: Int) -> Color {
        switch value {
        case 5...: .delete
        case 4: ListColor.color(3)
        default: .secondText
        }
    }
}

extension TaskItem {
    /// The chosen importance, raised as the day comes near: by 1 from two days before, and by 2 on the day and after it.
    /// It is never saved, so moving the task to a later day lowers it again.
    func importance(on today: Day) -> Int {
        let chosen = importance ?? Importance.regular
        guard let day = needsCheck(on: today) ? today : schedule.day else { return chosen }
        let raise = switch day.number - today.number {
        case ...0: 2
        case 1...2: 1
        default: 0
        }
        return min(chosen + raise, 5)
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
