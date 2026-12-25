import SwiftUI

/// From 1 to 5, and 5 is the most important.
enum Importance {
    static let all = [5, 4, 3, 2, 1]
    /// What a task without a choice counts as.
    static let regular = 3

    static func name(_ value: Int) -> String {
        switch value {
        case 5: "5, הכי חשוב"
        case 1: "1, הכי פחות"
        default: "\(value)"
        }
    }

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
        guard let day = schedule.day else { return chosen }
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
    let value: Int

    var body: some View {
        Text("\(value)")
            .font(.footnote.weight(.bold))
            .foregroundStyle(Importance.color(value))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Importance.color(value), lineWidth: 1.5) }
            .accessibilityLabel("חשיבות \(value)")
    }
}
