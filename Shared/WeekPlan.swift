import Foundation

/// The one place that decides which tasks are in a week. The app and the widget both use it.
///
/// - An open task from an earlier day counts as today's.
/// - An open task from an earlier week, with no day, counts as this week's.
/// - An important open task without any date shows in the current week.
/// - A passed day of a repeating task that was not ticked stays on its own day. Yesterday's shows beside today too, and is not counted there.
/// - A task that waits for an answer is not here until the day to check it. Then it counts as today's.
struct WeekPlan {
    struct DayPlan: Identifiable {
        let day: Day
        var open: [TaskItem] = []
        /// Repeating tasks that were not ticked on this day, which passed.
        var missed: [TaskItem] = []
        var doneCount = 0

        var id: Day { day }
        var total: Int { open.count { !$0.isDone } + missed.count + doneCount }
        var share: Double { total == 0 ? 0 : Double(doneCount) / Double(total) }
    }

    struct DoneEntry: Identifiable {
        let task: TaskItem
        let day: Day
        /// True for one date of a repeating task that is itself still open.
        let isOccurrence: Bool

        var id: String { task.id + day.iso + (isOccurrence ? "r" : "") }
    }

    let start: Day
    let today: Day
    private(set) var days: [DayPlan]
    /// Tasks for this week with no day.
    private(set) var loose: [TaskItem] = []
    /// Important tasks without a date. Only in the current week.
    private(set) var important: [TaskItem] = []
    /// Repeating tasks that were not ticked yesterday. Only in the current week, also when yesterday is in the one before.
    private(set) var fromYesterday: [TaskItem] = []
    private(set) var done: [DoneEntry] = []

    /// - Parameter keeping: tasks that were ticked a moment ago and still show in their place.
    init(tasks: [TaskItem], week: Day, today: Day, keeping: Set<String> = []) {
        start = week.weekStart
        self.today = today
        days = (0..<7).map { DayPlan(day: week.weekStart + $0) }

        for saved in tasks {
            let task = saved.rolled(to: today)
            for day in task.missedDays(on: today) {
                if let index = index(of: day) { days[index].missed.append(task) }
                if day == today - 1, start == today.weekStart { fromYesterday.append(task) }
            }
            for day in task.log { addDone(DoneEntry(task: task, day: day, isOccurrence: true)) }
            if task.isDone { addDone(DoneEntry(task: task, day: Self.doneDay(task, today: today), isOccurrence: false)) }
            guard !task.isDone || keeping.contains(task.id) else { continue }

            if task.isAway(on: today) { continue }
            if task.waiting != nil {
                if let index = index(of: today) { days[index].open.append(task) }
                continue
            }
            switch task.schedule {
            case .unplanned:
                if start == today.weekStart, let importance = task.importance, importance >= Importance.high { important.append(task) }
            case .day(let day):
                if let index = index(of: max(day, today)) { days[index].open.append(task) }
            case .week(let week):
                if max(week, today.weekStart) == start { loose.append(task) }
            }
        }
        for index in days.indices {
            days[index].open.sort(by: Self.order)
            days[index].missed.sort(by: Self.order)
        }
        fromYesterday.sort(by: Self.order)
        loose.sort(by: Self.order)
        important.sort(by: Self.order)
        done.sort { ($0.day, $0.task.createdAt) > ($1.day, $1.task.createdAt) }
    }

    /// Open tasks in the order they should be done.
    var open: [TaskItem] { planned + important }
    /// Those with a day or a week.
    var planned: [TaskItem] { days.flatMap(\.open) + loose }
    var left: Int { open.count { !$0.isDone } }
    var total: Int { left + done.count }
    var share: Double { total == 0 ? 0 : Double(done.count) / Double(total) }

    /// Days first, then times, then importance, then the order in which they were written.
    static func order(_ a: TaskItem, _ b: TaskItem) -> Bool {
        func rank(_ task: TaskItem) -> (Int, Int, Int, Date) {
            let planned = switch task.schedule {
            case .day(let day): day.number
            case .week(let start): (start + 6).number
            case .unplanned: Int.max
            }
            return (planned, task.time?.minutes ?? Int.max, -(task.importance ?? Importance.regular), task.createdAt)
        }
        return rank(a) < rank(b)
    }

    /// A task done early fills the ring of its own day, and one done late fills the day it was done.
    private static func doneDay(_ task: TaskItem, today: Day) -> Day {
        let doneOn = task.doneOn ?? today
        return max(task.schedule.day ?? doneOn, doneOn)
    }

    private func index(of day: Day) -> Int? {
        let index = day.number - start.number
        return days.indices.contains(index) ? index : nil
    }

    private mutating func addDone(_ entry: DoneEntry) {
        guard let index = index(of: entry.day) else { return }
        days[index].doneCount += 1
        done.append(entry)
    }
}
