import Foundation

/// How the open tasks of a list are sorted on its screen.
enum ListOrder: String, CaseIterable, Sendable {
    case byDate, byImportance, mine
}

extension AppData {
    /// - Parameter keeping: tasks that were ticked a moment ago and still show in their place.
    /// - Parameter withWaiting: also the tasks that wait for an answer.
    func openTasks(
        in lists: WidgetContent.Lists, order: ListOrder, today: Day, keeping: Set<String> = [], withWaiting: Bool = false
    ) -> [TaskItem] {
        let tasks = tasks
            .filter { withWaiting || !$0.isAway(on: today) }
            .filter { (lists == .all || lists == .only($0.listID)) && (!$0.isDone || keeping.contains($0.id)) }
            .sorted(by: WeekPlan.order)
        // Tasks with the same rank stay by date.
        func sorted(_ rank: (TaskItem) -> Int) -> [TaskItem] {
            tasks.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
        }
        return switch order {
        case .byDate: tasks
        case .byImportance: sorted { -$0.importance(on: today) }
        // A task that was never placed goes last.
        case .mine: sorted { $0.listOrder ?? .max }
        }
    }

    /// Saves the order in which the person put these tasks. There is one order for all lists:
    /// the tasks change places among themselves, and all others stay where they are.
    mutating func arrange(_ ids: [String]) {
        var all = openTasks(in: .all, order: .mine, today: Day(.now), withWaiting: true).map(\.id)
        let moved = Set(ids)
        let places = all.indices.filter { moved.contains(all[$0]) }
        for (place, id) in zip(places, ids.filter(Set(all).contains)) { all[place] = id }
        for (place, id) in all.enumerated() {
            if let index = tasks.firstIndex(where: { $0.id == id }) { tasks[index].listOrder = place }
        }
    }

    /// Tasks that hold every word, in the name, the notes, the steps, the name of the list or who has to answer.
    func search(_ text: String) -> [TaskItem] {
        let words = text.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return [] }
        return tasks.filter { task in
            var places = [task.title, task.note, list(task.listID)?.name ?? PastedTasks.generalList] + task.steps.map(\.title)
            if let from = task.waiting?.from { places.append(from) }
            return words.allSatisfy { word in places.contains { $0.localizedStandardContains(word) } }
        }
    }
}

/// The tasks are saved only on the phone, so the app asks for a backup once a week.
enum BackupReminder {
    /// Both days are saved as text, and empty when there is none.
    static func isDue(last: String, snoozed: String, today: Day) -> Bool {
        guard snoozed != today.iso else { return false }
        guard let day = Day(iso: last) else { return true }
        return today.number - day.number >= 7
    }
}
