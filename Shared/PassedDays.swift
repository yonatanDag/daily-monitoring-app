import Foundation

/// The days of a repeating task that passed without a tick.
///
/// The task itself always stands at its current date. When a new date comes, the earlier one goes into `missed`,
/// so each of them can be ticked for itself: yesterday beside today, and up to a week back on its own day.
extension TaskItem {
    /// How many days back a day can still be ticked.
    static let missedLimit = 7

    /// The days that can be ticked now.
    func missedDays(on today: Day) -> [Day] {
        guard !isDone, repeats != nil, !isAway(on: today) else { return [] }
        return (missed ?? []).filter { $0 >= today - Self.missedLimit && $0 <= today && $0 != schedule.day }
    }

    /// Goes on to the newest date that has come. A weekly task stays at its date until the next one comes.
    /// - Parameter alsoWaiting: a task that waits for an answer keeps its date, unless it is finished now.
    mutating func roll(to today: Day, alsoWaiting: Bool = false) {
        guard !isDone, waiting == nil || alsoWaiting, let rule = repeats, let day = schedule.day, day < today else { return }
        let base = min(repeatsFrom ?? day, day)
        let latest = base + (today.number - base.number) / rule.days * rule.days
        guard latest > day else { return }

        let first = today - Self.missedLimit
        var passed = Set(missed ?? []).union([day])
        var date = latest - rule.days
        while date > day, date >= first {
            passed.insert(date)
            date = date - rule.days
        }
        let left = passed.filter { $0 >= first && !log.contains($0) }.sorted()
        missed = left.isEmpty ? nil : left
        // These ticks belong to the date that passed.
        let steps = steps.filter(\.isDone).map(\.id)
        earlierSteps = steps.isEmpty ? nil : steps
        repeatsFrom = nil
        var next = latest
        while log.contains(next) { next = next + rule.days }
        schedule = .day(next)
    }

    func rolled(to today: Day) -> TaskItem {
        var task = self
        task.roll(to: today)
        return task
    }

    /// Ticks one passed day. The current date and the next one stay as they are.
    mutating func finishMissed(_ day: Day) -> Bool {
        guard !isDone, repeats != nil, let days = missed, days.contains(day) else { return false }
        if day == days.max(), let earlier = earlierSteps {
            for step in steps.indices where earlier.contains(steps[step].id) { steps[step].isDone = false }
            earlierSteps = nil
        }
        setMissed(day, false)
        addToLog(day)
        return true
    }

    mutating func setMissed(_ day: Day, _ isMissed: Bool) {
        var days = Set(missed ?? [])
        if isMissed { days.insert(day) } else { days.remove(day) }
        missed = days.isEmpty ? nil : days.sorted()
    }

    mutating func addToLog(_ day: Day) {
        guard !log.contains(day) else { return }
        log = Array((log + [day]).sorted().suffix(120))
    }
}

extension AppData {
    mutating func roll(to today: Day) {
        for index in tasks.indices { tasks[index].roll(to: today) }
    }

    func rolled(to today: Day) -> AppData {
        var data = self
        data.roll(to: today)
        return data
    }
}
