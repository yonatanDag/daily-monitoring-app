import Foundation

/// Every change to the tasks that has a rule behind it. The app and the widget both use these.
extension AppData {
    /// - Parameter expected: what the caller saw. A tap on an outdated widget must not finish
    ///   the next date of a repeating task. It finishes the date that the widget showed, also when that is a passed one.
    @discardableResult
    mutating func finish(_ id: String, today: Day, expected: Schedule? = nil) -> Bool {
        guard let index = tasks.firstIndex(where: { $0.id == id }), !tasks[index].isDone else { return false }
        tasks[index].roll(to: today, alsoWaiting: true)
        if let expected, expected != tasks[index].schedule {
            return expected.day.map { tasks[index].finishMissed($0) } ?? false
        }

        if let rule = tasks[index].repeats, case .day(let day) = tasks[index].schedule {
            var next = tasks[index].repeatsFrom ?? day
            repeat { next = next + rule.days } while next <= max(day, today) || tasks[index].log.contains(next)
            tasks[index].repeatsFrom = nil
            tasks[index].addToLog(day)
            tasks[index].earlierSteps = nil
            tasks[index].schedule = .day(next)
            // The answer belonged to this date.
            tasks[index].waiting = nil
            for step in tasks[index].steps.indices { tasks[index].steps[step].isDone = false }
        } else {
            tasks[index].isDone = true
            tasks[index].doneOn = today
        }
        return true
    }

    /// - Parameter occurrence: the logged day to reopen, for a repeating task. A passed day opens alone,
    ///   and the current date stays. The newest date opens the task itself.
    mutating func reopen(_ id: String, occurrence: Day? = nil, today: Day = Day(.now)) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        if let occurrence {
            guard let entry = tasks[index].log.lastIndex(of: occurrence) else { return }
            tasks[index].log.remove(at: entry)
            if !tasks[index].isDone {
                guard let rule = tasks[index].repeats, let next = tasks[index].schedule.day, next > occurrence else { return }
                guard occurrence + rule.days > today else {
                    tasks[index].setMissed(occurrence, true)
                    return
                }
                // It may have been done late, and must still return to its own weekday.
                var date = tasks[index].repeatsFrom ?? next
                while date > occurrence { date = date - rule.days }
                tasks[index].repeatsFrom = date == occurrence ? nil : date
            }
            tasks[index].schedule = .day(occurrence)
        }
        tasks[index].isDone = false
        tasks[index].doneOn = nil
    }

    /// Moves only this date. A weekly task returns to its own weekday afterwards.
    /// A task that came back to be checked waits one more day, and keeps its own date.
    mutating func moveToTomorrow(_ id: String, today: Day) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        if tasks[index].waiting != nil {
            tasks[index].waiting?.checkOn = today + 1
            return
        }
        tasks[index].roll(to: today)
        if tasks[index].repeats != nil, tasks[index].repeatsFrom == nil {
            tasks[index].repeatsFrom = tasks[index].schedule.day
        }
        tasks[index].schedule = .day(today + 1)
    }

    mutating func reschedule(_ id: String, to schedule: Schedule) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].schedule = schedule
        tasks[index].repeatsFrom = nil
        if schedule.day == nil {
            tasks[index].time = nil
            tasks[index].repeats = nil
            tasks[index].missed = nil
        }
    }

    mutating func setInWidget(_ id: String, _ isShown: Bool) {
        guard let index = tasks.firstIndex(where: { $0.id == id }),
              isShown != (tasks[index].widgetOrder != nil) else { return }
        // A newly chosen task goes last.
        tasks[index].widgetOrder = isShown ? (tasks.compactMap(\.widgetOrder).max() ?? -1) + 1 : nil
    }

    /// Puts back an earlier copy of a task, also when it was deleted.
    mutating func restore(_ task: TaskItem) {
        if let index = tasks.firstIndex(where: { $0.id == task.id }) {
            tasks[index] = task
        } else {
            tasks.append(task)
        }
    }

    /// The list's tasks stay, in the general list.
    mutating func deleteList(_ id: String) {
        lists.removeAll { $0.id == id }
        for index in tasks.indices where tasks[index].listID == id { tasks[index].listID = nil }
    }

    /// The color that the fewest lists use.
    var nextColor: Int {
        (0..<ListColor.count).min { a, b in
            lists.count { $0.color == a } < lists.count { $0.color == b }
        } ?? 0
    }
}
