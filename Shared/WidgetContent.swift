import Foundation

/// Which tasks a widget shows. The rule of the week itself is in WeekPlan.
struct WidgetContent {
    enum Show: Sendable {
        /// What the app's own setting says: all open tasks of now, or the chosen ones.
        case automatic
        case today
        case chosen
    }

    enum Order: Sendable { case byImportance, byDate, byList }

    enum Lists: Hashable, Sendable {
        case all
        /// nil is the general list.
        case only(String?)
    }

    let title: String
    let tasks: [TaskItem]
    let doneCount: Int
    /// How many wait for an answer. They are never among the tasks, and never count as left.
    let waitingCount: Int

    /// The ones that get rows of their own, in the automatic widget.
    let waiting: [TaskItem]
    /// The person has to choose tasks, and none is chosen.
    let isNothingChosen: Bool
    private let today: Day
    private let order: Order

    enum Row: Equatable, Identifiable {
        case task(TaskItem), waiting(TaskItem)

        var id: String {
            switch self {
            case .task(let task), .waiting(let task): task.id
            }
        }
    }

    /// What fits into this many rows. What waits takes empty rows and those of tasks with an importance of 3 and less,
    /// and never one of a more important task.
    func rows(_ count: Int) -> [Row] {
        func isHigh(_ task: TaskItem) -> Bool { task.importance(on: today) >= Importance.high }
        var shown = Array(tasks.prefix(count))
        let waiting = waiting.prefix(count - shown.count { isHigh($0) })
        while shown.count + waiting.count > count, let last = shown.lastIndex(where: { !isHigh($0) }) { shown.remove(at: last) }
        var rows = shown.map(Row.task)
        // By importance they come before the first of 3 and less. In another order they come last.
        let place = order == .byImportance ? shown.firstIndex { !isHigh($0) } ?? shown.count : shown.count
        rows.insert(contentsOf: waiting.map(Row.waiting), at: place)
        return rows
    }

    var left: Int { tasks.count }
    var total: Int { left + doneCount }
    var share: Double { total == 0 ? 0 : Double(doneCount) / Double(total) }
    var next: TaskItem? { tasks.first }

    init(data: AppData, today: Day, show: Show = .automatic, lists: Lists = .all, order: Order = .byDate) {
        self.today = today
        self.order = order
        // The file may be from before midnight. A tick then belongs to the date that is shown.
        let data = data.rolled(to: today)
        let inLists = data.tasks.filter {
            switch lists {
            case .all: true
            case .only(let id): $0.listID == id
            }
        }
        waitingCount = inLists.count { !$0.isDone && $0.isAway(on: today) }
        let show = show == .automatic && data.widgetMode == .chosen ? Show.chosen : show
        let ids = Set(inLists.map(\.id))
        waiting = show == .automatic ? data.waitingTasks(today: today).filter { ids.contains($0.id) } : []
        isNothingChosen = show == .chosen && !inLists.contains { $0.widgetOrder != nil && !$0.isDone }
        var tasks: [TaskItem]
        switch show {
        case .automatic:
            let plan = WeekPlan(tasks: inLists, week: today, today: today)
            // Tasks without a day come too, so the widget is not empty while something is left to do.
            let unplanned = inLists.filter { !$0.isDone && $0.schedule == .unplanned && $0.waiting == nil }.sorted(by: WeekPlan.order)
            (title, tasks, doneCount) = (unplanned.isEmpty ? "השבוע" : "המשימות שלי", plan.planned + unplanned, plan.done.count)
        case .today:
            let day = WeekPlan(tasks: inLists, week: today, today: today).days[today.weekday]
            (title, tasks, doneCount) = ("היום", day.open, day.doneCount)
        case .chosen:
            let chosen = inLists.filter { $0.widgetOrder != nil }
            title = "המשימות שלי"
            tasks = chosen.filter { !$0.isDone && !$0.isAway(on: today) }.sorted(by: WeekPlan.order)
            doneCount = WeekPlan(tasks: chosen, week: today, today: today).done.count
        }
        if order == .byImportance {
            // Tasks of the same importance stay by date.
            tasks = tasks.enumerated()
                .sorted { (-$0.element.importance(on: today), $0.offset) < (-$1.element.importance(on: today), $1.offset) }
                .map(\.element)
        }
        if order == .byList {
            let places = Dictionary(data.lists.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
            func place(_ task: TaskItem) -> Int { task.listID.flatMap { places[$0] } ?? Int.max }
            // Within a list the order stays by date.
            tasks = tasks.enumerated()
                .sorted { (place($0.element), $0.offset) < (place($1.element), $1.offset) }
                .map(\.element)
        }
        self.tasks = tasks
    }
}
