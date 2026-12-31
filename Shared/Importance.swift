import Foundation

/// From 1 to 5, and 5 is the most important.
enum Importance {
    static let all = 1...5
    /// What a task without a choice counts as.
    static let regular = 3
    /// From here on a task without a day shows in the current week too.
    static let high = 4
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
