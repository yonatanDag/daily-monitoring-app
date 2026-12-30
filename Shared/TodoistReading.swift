import Foundation

/// The way back: what others changed in Todoist, and how it gets into the tasks on the phone.
///
/// Three states of a task are compared: what both sides had last (`items`), Todoist now, and the phone now.
/// A detail that changed only in Todoist is taken. When it changed on both sides, the phone wins.
extension TodoistCopy {
    /// More changes than this at once are not taken before the person agreed.
    static let manyChanges = 10

    /// Something that is different in Todoist.
    struct Incoming: Codable, Equatable, Identifiable, Sendable {
        enum State: String, Codable, Sendable { case open, done, gone }
        enum Reason: String, Codable, Sendable { case first, many, deleted, early, twin }

        /// The id of the task on the phone, also for a task that will be new there.
        var key: String
        var state: State
        /// How it looks in Todoist now, or how it looked last.
        var item: Item
        /// The name of its section, because it may be a new one.
        var section: String?
        var completedAt: Date?
        /// Why the person has to decide.
        var reason: Reason?

        var id: String { key }
    }

    // MARK: Finding what is different

    /// Open tasks that Todoist does not list any more, by their ids there. They were finished, deleted or moved away.
    func missing(_ remote: Remote, _ data: AppData) -> [String] {
        let there = Set(remote.items.filter { $0.project_id == project && $0.is_deleted != true }.map(\.id))
        return data.tasks.compactMap { task in
            guard !task.isDone, let known = items[task.id], !known.isDone, !there.contains(known.remoteID) else { return nil }
            return known.remoteID
        }
    }

    /// Everything that is different in Todoist and would change something on the phone.
    /// - Parameter completed: which of the missing ones were finished, by their ids in Todoist. The others are gone.
    mutating func incoming(_ remote: Remote, completed: [String: Date], data: AppData, today: Day) -> [Incoming] {
        guard let project else { return [] }
        let names = Dictionary(remote.sections.map { ($0.id, $0.name) }) { first, _ in first }
        let here = remote.items.filter { $0.project_id == project && $0.is_deleted != true }
        let byID = Dictionary(here.map { ($0.id, $0) }) { first, _ in first }
        let asked = Dictionary((pending ?? []).map { ($0.key, $0) }) { first, _ in first }
        let linked = Set(items.values.map(\.remoteID))
        var found: [Incoming] = []

        func open(_ key: String, _ other: Remote.Item) -> Incoming {
            Incoming(key: key, state: .open, item: Item(other), section: other.section_id.flatMap { names[$0] })
        }

        for task in data.tasks {
            guard let known = items[task.id] else { continue }
            let other = byID[known.remoteID]
            if let other, other.checked != true {
                // Finished on the phone a moment ago. That is sent, and nothing is taken.
                guard known.isDone || !task.isDone else { continue }
                found.append(open(task.id, other))
            } else if !known.isDone, !task.isDone {
                if let date = completed[known.remoteID] ?? (other == nil ? nil : .now) {
                    var one = Incoming(key: task.id, state: .done, item: known, completedAt: date)
                    // A tick for a day that passed is not early, also when the phone is already at a later date.
                    if task.repeats != nil, let day = task.schedule.day, day > today, (Facts(known).when.day ?? day) >= day {
                        one.reason = .early
                    }
                    found.append(one)
                } else {
                    found.append(Incoming(key: task.id, state: .gone, item: known, reason: .deleted))
                }
            }
        }
        for other in here where other.checked != true && other.parent_id == nil && !linked.contains(other.id) {
            var one = open(Self.newKey(other.id), other)
            let name = QuickText.clean(other.content)
            if data.tasks.contains(where: { !$0.isDone && QuickText.clean($0.title) == name }) { one.reason = .twin }
            found.append(one)
        }

        found = found.filter { one in
            let (before, after) = preview(one, data, today: today)
            if before == after { settle(one) }
            return before != after
        }
        let isFirst = hasRead != true
        let isMany = found.count { $0.reason == nil && asked[$0.key] == nil } > Self.manyChanges
        for index in found.indices where found[index].reason == nil {
            found[index].reason = asked[found[index].key]?.reason ?? (isFirst ? .first : isMany ? .many : nil)
        }
        return found
    }

    /// The same id each time, so that a task is not added twice when the app was stopped in the middle.
    static func newKey(_ remoteID: String) -> String { "todoist-\(remoteID)" }

    /// What the task would become.
    func preview(_ incoming: Incoming, _ data: AppData, today: Day) -> (before: TaskItem?, after: TaskItem?) {
        var copy = self, new = data
        // A fixed moment, so that looking twice gives the same.
        copy.take(incoming, into: &new, today: today, at: incoming.completedAt ?? .distantPast)
        return (data.task(incoming.key), new.task(incoming.key))
    }

    // MARK: Deciding

    /// Puts the change into the tasks on the phone.
    mutating func take(_ incoming: Incoming, into data: inout AppData, today: Day, at date: Date = .now) {
        let key = incoming.key
        let index = data.tasks.firstIndex { $0.id == key }
        switch incoming.state {
        case .gone:
            data.tasks.removeAll { $0.id == key }
        case .done:
            guard let index, let known = items[key] else { break }
            if data.tasks[index].repeats != nil {
                // It was done for the date that Todoist knew. If the phone is at another one, that one is still open.
                let facts = Facts(known)
                if facts.waiting == nil, let day = facts.when.day, data.finish(key, today: today, expected: .day(day)) { break }
                guard item(for: data.tasks[index], in: data, today: today).due == known.due else { break }
                data.finish(key, today: today)
            } else {
                data.finish(key, today: incoming.completedAt.map { min(Day($0), today) } ?? today)
            }
        case .open:
            if let index {
                if let known = items[key], known.isDone || !data.tasks[index].isDone { merge(incoming, known, index, &data, today) }
            } else if items[key] == nil {
                add(incoming, &data, today, date)
            }
        }
        settle(incoming)
    }

    /// Leaves the phone as it is. What is different is then sent, so Todoist becomes like the phone.
    mutating func refuse(_ incoming: Incoming) { settle(incoming) }

    /// From now on this is what both sides had last.
    private mutating func settle(_ incoming: Incoming) {
        pending?.removeAll { $0.key == incoming.key }
        switch incoming.state {
        case .gone: forget(incoming.key)
        case .done:
            for key in items.keys where key == incoming.key || items[key]?.parent == incoming.key { items[key]?.isDone = true }
        case .open: items[incoming.key] = incoming.item
        }
    }

    private mutating func add(_ incoming: Incoming, _ data: inout AppData, _ today: Day, _ date: Date) {
        let facts = Facts(incoming.item)
        var task = TaskItem(id: incoming.key, title: facts.title, note: facts.note, createdAt: date)
        task.listID = listID(incoming, &data)
        task.importance = facts.importance ?? Self.importance(priority: incoming.item.priority)
        if let waiting = facts.waiting {
            task.waiting = Waiting(
                from: waiting.from, since: waiting.since ?? today, askedAgain: waiting.askedAgain, checkOn: facts.when.day)
        } else {
            facts.when.put(into: &task)
        }
        data.tasks.append(task)
    }

    private mutating func merge(_ incoming: Incoming, _ known: Item, _ index: Int, _ data: inout AppData, _ today: Day) {
        if known.isDone, data.tasks[index].isDone { data.reopen(incoming.key) }
        let old = Facts(known), new = Facts(incoming.item)
        let task = data.tasks[index]
        var mine = Facts(item(for: task, in: data, today: today))
        // At midnight a repeating task goes on to its new date by itself. The person did not change it.
        if let day = old.when.day, task.missed?.contains(day) == true, let now = task.schedule.day, now <= today { mine.when.day = day }
        /// True when it changed in Todoist and not on the phone.
        func isTaken<T: Equatable>(_ part: KeyPath<Facts, T>) -> Bool {
            new[keyPath: part] != old[keyPath: part] && mine[keyPath: part] == old[keyPath: part]
        }

        if isTaken(\.title) { data.tasks[index].title = new.title }
        if isTaken(\.note) { data.tasks[index].note = new.note }
        // A list that is not in Todoist yet has no section, and is not the general list.
        let hasNewList = data.list(task.listID).map { sections[$0.id] == nil } ?? false
        if isTaken(\.section), !hasNewList {
            let list = listID(incoming, &data)
            data.tasks[index].listID = list
        }
        if mine.importance == old.importance {
            if let importance = new.importance, importance != old.importance {
                data.tasks[index].importance = importance
            } else if incoming.item.priority != known.priority, new.importance == old.importance {
                data.tasks[index].importance = Self.importance(priority: incoming.item.priority) ?? min(task.importance ?? 2, 2)
            }
        }
        if isTaken(\.waiting) {
            if let waiting = new.waiting {
                var own = task.waiting ?? Waiting(since: waiting.since ?? today)
                // The line may be missing in Todoist, and then nothing is known.
                if let from = waiting.from, from != old.waiting?.from { own.from = from }
                if let since = waiting.since, since != old.waiting?.since { own.since = since }
                if let again = waiting.askedAgain, again != old.waiting?.askedAgain { own.askedAgain = again }
                data.tasks[index].waiting = own
            } else {
                data.tasks[index].waiting = nil
            }
        }
        // The date in Todoist is the day to check while the task waits, so it counts only when both sides agree about that.
        if isTaken(\.when), (data.tasks[index].waiting != nil) == (new.waiting != nil) {
            if new.waiting != nil {
                data.tasks[index].waiting?.checkOn = new.when.day
            } else {
                new.when.put(into: &data.tasks[index])
            }
        }
    }

    private mutating func listID(_ incoming: Incoming, _ data: inout AppData) -> String? {
        guard let section = incoming.item.section else { return nil }
        if let known = sections.first(where: { $0.value.remoteID == section })?.key, data.list(known) != nil { return known }
        guard let name = incoming.section.map(QuickText.clean), !name.isEmpty, name != PastedTasks.generalList else { return nil }
        let list = data.lists.first { QuickText.clean($0.name) == name } ?? {
            let list = TaskList(name: name, color: data.nextColor)
            data.lists.append(list)
            return list
        }()
        if sections[list.id] == nil { sections[list.id] = Section(remoteID: section, name: incoming.section ?? name) }
        return list.id
    }

    /// Someone may set only the priority. The regular one says nothing.
    private static func importance(priority: Int) -> Int? { (2...4).contains(priority) ? priority + 1 : nil }

    /// All tasks were replaced by a backup. What the backup does not have is not deleted in Todoist: the person is asked about it.
    mutating func restored(_ data: AppData) {
        let tasks = Set(data.tasks.map(\.id))
        items = items.filter { tasks.contains($0.value.parent ?? $0.key) }
        (pending, hasRead, isUnsure) = (nil, nil, true)
    }
}

// MARK: Reading the details

extension TodoistCopy {
    /// The details of an item as the app understands them, whoever wrote it.
    struct Facts: Equatable {
        struct WaitingFacts: Equatable {
            var from: String?
            var since: Day?
            var askedAgain: Day?
        }

        struct When: Equatable {
            var day: Day?
            var time: ClockTime?
            var isWeek = false
            var repeats: RepeatRule?

            func put(into task: inout TaskItem) {
                task.repeatsFrom = nil
                task.schedule = day.map { isWeek ? .week($0.weekStart) : .day($0) } ?? .unplanned
                task.time = task.schedule.day == nil ? nil : time
                let rule = task.schedule.day == nil ? nil : repeats
                if rule != task.repeats { task.missed = nil }
                task.repeats = rule
            }
        }

        var title: String
        var note: String
        var section: String?
        var importance: Int?
        var waiting: WaitingFacts?
        var when = When()

        init(_ item: Item) {
            title = item.content.trimmingCharacters(in: .whitespacesAndNewlines)
            section = item.section
            importance = item.labels.compactMap(TodoistCopy.importance(label:)).max()

            let isWaiting = item.labels.contains(TodoistCopy.waitingLabel)
            let text = item.description.trimmingCharacters(in: .whitespacesAndNewlines)
            let line = Self.waitingLine(text, isWaiting: isWaiting)
            note = (line?.rest ?? text).trimmingCharacters(in: .whitespacesAndNewlines)
            if isWaiting { waiting = line?.facts ?? WaitingFacts() }

            guard let due = item.due, let day = Day(iso: String(due.prefix(10))) else { return }
            when.day = day
            if due.count >= 16 {
                let parts = due.dropFirst(11).prefix(5).split(separator: ":").compactMap { Int($0) }
                if parts.count == 2 { when.time = ClockTime(hour: parts[0], minute: parts[1]) }
            }
            // Another day than the Saturday was chosen for the task itself.
            when.isWeek = !isWaiting && item.labels.contains(TodoistCopy.weekLabel) && day.weekday == 6 && when.time == nil
            if !isWaiting, !when.isWeek {
                when.repeats = item.labels.contains(TodoistCopy.dailyLabel) ? .daily
                    : item.labels.contains(TodoistCopy.weeklyLabel) ? .weekly : nil
            }
        }

        /// The line that `item(for:)` writes above the note.
        private static func waitingLine(_ text: String, isWaiting: Bool) -> (facts: WaitingFacts, rest: String)? {
            let lines = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            let first = lines[0].trimmingCharacters(in: .whitespaces) as NSString
            let day = #"(\d{4}-\d{2}-\d{2})"#
            let full = "^מחכה לתשובה(?: מ: (.+?))?, מאז \(day)(?:, פנייה נוספת \(day))?$"
            let short = "^מחכה לתשובה(?: מ: (.+))?$"
            for pattern in isWaiting ? [full, short] : [full] {
                guard let match = try? NSRegularExpression(pattern: pattern)
                    .firstMatch(in: first as String, range: NSRange(location: 0, length: first.length)) else { continue }
                func part(_ group: Int) -> String? {
                    guard group < match.numberOfRanges, match.range(at: group).location != NSNotFound else { return nil }
                    return first.substring(with: match.range(at: group))
                }
                return (
                    WaitingFacts(from: part(1), since: part(2).flatMap(Day.init(iso:)), askedAgain: part(3).flatMap(Day.init(iso:))),
                    lines.count > 1 ? lines[1] : "")
            }
            return nil
        }
    }

    static let weekLabel = "במהלך_השבוע"
    static let dailyLabel = "כל_יום"
    static let weeklyLabel = "כל_שבוע"
    static let waitingLabel = "מחכה_לתשובה"

    static func importance(label: String) -> Int? {
        guard label.hasPrefix("חשיבות_"), let value = Int(label.dropFirst(7)), Importance.all.contains(value) else { return nil }
        return value
    }

    static func isOwn(_ label: String) -> Bool {
        [weekLabel, dailyLabel, weeklyLabel, waitingLabel].contains(label) || importance(label: label) != nil
    }

    /// "2026-12-24" or "2026-12-24T18:30:00" here, whatever form and time zone Todoist gives.
    static func localDue(_ text: String) -> String {
        guard text.count > 10 else { return text }
        guard text.hasSuffix("Z") else { return String(text.prefix(16)) + ":00" }
        guard let date = try? Date(String(text.prefix(19)) + "Z", strategy: .iso8601) else { return text }
        return "\(Day(date).iso)T\(ClockTime(date).text):00"
    }
}

extension TodoistCopy.Item {
    init(_ other: TodoistCopy.Remote.Item) {
        let labels = other.labels ?? []
        let others = labels.filter { !TodoistCopy.isOwn($0) }.sorted()
        self.init(
            remoteID: other.id, content: other.content, description: other.description ?? "",
            due: other.due.map { TodoistCopy.localDue($0.date) }, labels: labels.filter(TodoistCopy.isOwn).sorted(),
            priority: other.priority ?? 1, section: other.section_id, extraLabels: others.isEmpty ? nil : others)
    }
}

/// One task of Todoist by itself.
struct TodoistTask: Decodable, Sendable {
    let id: String, checked: Bool?, is_deleted: Bool?, completed_at: String?

    /// When it was finished, or nil when it was not, or was deleted.
    var finished: Date? {
        guard checked == true, is_deleted != true else { return nil }
        return completed_at.flatMap { try? Date(String($0.prefix(19)) + "Z", strategy: .iso8601) } ?? .now
    }
}

// MARK: What changed, for the person

/// One change that came from Todoist, with the way back.
struct OutsideChange: Codable, Equatable, Identifiable, Sendable {
    enum Kind { case added, edited, done, reopened, deleted }

    var id = UUID().uuidString
    var date: Date
    var before: TaskItem?
    var after: TaskItem?
    var isUndone = false

    var title: String { (after ?? before)?.title ?? "" }

    var kind: Kind {
        guard let before else { return .added }
        guard let after else { return .deleted }
        if before.isDone != after.isDone { return after.isDone ? .done : .reopened }
        return Set(after.log).isSubset(of: before.log) ? .edited : .done
    }

    var name: String {
        switch kind {
        case .added: "משימה חדשה"
        case .edited: "שינוי"
        case .done: "בוצע"
        case .reopened: "נפתחה מחדש"
        case .deleted: "נמחקה"
        }
    }

    /// Each detail that changed, in a line of its own.
    func lines(_ data: AppData, today: Day) -> [String] {
        guard let after else { return [] }
        func list(_ task: TaskItem) -> String { data.list(task.listID)?.name ?? PastedTasks.generalList }
        func when(_ task: TaskItem) -> String { AgentMessage.when(task, today: today) ?? "בלי תאריך" }
        let old = before ?? TaskItem(title: after.title)
        var lines: [String] = []
        if old.title != after.title { lines.append("השם הקודם: \(old.title)") }
        if old.schedule != after.schedule || old.time != after.time {
            lines.append(before == nil ? "מועד: \(when(after))" : "מועד: \(when(old)), עכשיו \(when(after))")
        }
        if before != nil, old.schedule == after.schedule {
            lines += Set(after.log).subtracting(old.log).sorted().map { "סומן על: \(AgentMessage.date($0))" }
        }
        if old.repeats != after.repeats { lines.append("חזרה: \(HebrewText.repeats(after.repeats))") }
        if before == nil || old.listID != after.listID { lines.append("רשימה: \(list(after))") }
        if old.importance != after.importance { lines.append("חשיבות: \(after.importance.map(String.init) ?? "לא נבחרה")") }
        if old.waiting != after.waiting {
            lines.append(after.waiting?.summary(today: today) ?? "כבר לא מחכה לתשובה")
            if let day = after.waiting?.checkOn, day != old.waiting?.checkOn { lines.append("לבדוק שוב: \(AgentMessage.date(day))") }
        }
        if old.note != after.note { lines.append(after.note.isEmpty ? "ההערה נמחקה" : "הערה: \(after.note.prefix(200))") }
        return lines
    }

    /// Puts back only what this change did. What the person changed since then stays.
    func undo(in data: inout AppData) {
        guard let before else {
            data.tasks.removeAll { $0.id == after?.id }
            return
        }
        guard let after else {
            if data.task(before.id) == nil { data.tasks.append(before) }
            return
        }
        guard let index = data.tasks.firstIndex(where: { $0.id == before.id }) else { return }
        func back<T: Equatable>(_ part: WritableKeyPath<TaskItem, T>) {
            if data.tasks[index][keyPath: part] == after[keyPath: part] { data.tasks[index][keyPath: part] = before[keyPath: part] }
        }
        back(\.title)
        back(\.note)
        back(\.listID)
        back(\.importance)
        back(\.waiting)
        back(\.steps)
        // These belong together: half of them would make a date without its rule.
        let task = data.tasks[index]
        if (task.schedule, task.time, task.repeats, task.isDone, task.log, task.missed)
            == (after.schedule, after.time, after.repeats, after.isDone, after.log, after.missed) {
            back(\.schedule)
            back(\.time)
            back(\.repeats)
            back(\.repeatsFrom)
            back(\.isDone)
            back(\.doneOn)
            back(\.log)
            back(\.missed)
            back(\.earlierSteps)
        }
    }

    func canUndo(_ data: AppData) -> Bool {
        var new = data
        undo(in: &new)
        return !isUndone && new != data
    }
}
