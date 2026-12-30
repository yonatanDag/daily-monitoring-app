import Foundation

/// A copy of the tasks in Todoist, so that an agent can work with them. This part sends, and `TodoistReading` takes changes back.
///
/// This is what was sent so far. Only the difference from it is sent, so what others add in Todoist stays.
/// It is kept apart from the tasks, so their file and the backups stay as they are.
struct TodoistCopy: Codable, Equatable, Sendable {
    /// A project of its own. An older project with the same tasks is never touched.
    static let projectName = "המשימות מהאייפון"
    /// Todoist takes up to 100 commands at once.
    static let batch = 90

    struct Section: Codable, Equatable, Sendable {
        var remoteID: String
        var name: String
    }

    /// A task, or a step, which is a task under another one.
    struct Item: Codable, Equatable, Sendable {
        var remoteID = ""
        var content: String
        var description = ""
        /// "2026-12-24" or "2026-12-24T18:30:00", in the time zone of the person.
        var due: String?
        var labels: [String] = []
        /// 4 is the most urgent in Todoist, and 1 is the regular one.
        var priority = 1
        /// The id of the section in Todoist. nil is the general list.
        var section: String?
        /// The key of the task that this step belongs to.
        var parent: String?
        var isDone = false
        /// Labels that others added in Todoist. They are sent back together with ours.
        var extraLabels: [String]?
    }

    var project: String?
    /// By the id of the list on the phone.
    var sections: [String: Section] = [:]
    /// By the id of the task on the phone, and by `stepKey` for a step.
    var items: [String: Item] = [:]
    /// True when an answer may have been lost, so Todoist may have more than is known here. Then it is read before anything is sent.
    var isUnsure = true
    var lastCopy: Date?
    /// Optional, like everything added later, so the file of an older build can still be read.
    /// True after the first reading of changes that others made.
    var hasRead: Bool?
    /// What waits for a decision of the person. Nothing is sent for these tasks until then.
    var pending: [Incoming]?

    static func stepKey(_ task: String, _ step: String) -> String { "\(task)/\(step)" }

    func openCount(_ data: AppData) -> Int {
        data.tasks.count { !$0.isDone && items[$0.id]?.isDone == false }
    }

    // MARK: What a task looks like in Todoist

    func item(for task: TaskItem, in data: AppData, today: Day) -> Item {
        var item = Item(content: Self.content(task.title), description: Self.short(task.note, 16_000))
        switch task.schedule {
        case .unplanned: break
        case .day(let day):
            item.due = task.time.map { "\(day.iso)T\($0.text):00" } ?? day.iso
            if let rule = task.repeats { item.labels.append(rule == .daily ? Self.dailyLabel : Self.weeklyLabel) }
        case .week(let start):
            // Todoist has no weeks. An open task of an earlier week counts as this week's.
            item.due = (max(start, today.weekStart) + 6).iso
            item.labels.append(Self.weekLabel)
        }
        if let waiting = task.waiting {
            // Its own date is not a thing to do now, so Todoist must not show it as late.
            item.due = waiting.checkOn?.iso
            item.labels.removeAll { $0 == Self.weekLabel }
            item.labels.append(Self.waitingLabel)
            // The day and not the number of days, which would have to be sent anew every day.
            var text = "מחכה לתשובה"
            if let from = waiting.from { text += " מ: \(Self.short(from, 200))" }
            text += ", מאז \(waiting.since.iso)"
            if let again = waiting.askedAgain { text += ", פנייה נוספת \(again.iso)" }
            item.description = [text, Self.short(task.note, 15_000)].filter { !$0.isEmpty }.joined(separator: "\n\n")
        }
        if let importance = task.importance {
            item.labels.append("חשיבות_\(importance)")
            item.priority = max(1, importance - 1)
        }
        item.labels.sort()
        item.section = data.list(task.listID).flatMap { sections[$0.id]?.remoteID }
        item.isDone = task.isDone
        return item
    }

    private static func item(for step: Step, of task: TaskItem) -> Item {
        Item(content: content(step.title), parent: task.id, isDone: step.isDone)
    }

    private static func content(_ title: String) -> String {
        let text = short(title, 500)
        return text.isEmpty ? "בלי שם" : text
    }

    private static func short(_ text: String, _ length: Int) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(length))
    }

    // MARK: What to send

    enum Argument: Encodable, Equatable, Sendable {
        case text(String), number(Int), flag(Bool), texts([String]), due(String?)

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .text(let value): try container.encode(value)
            case .number(let value): try container.encode(value)
            case .flag(let value): try container.encode(value)
            case .texts(let value): try container.encode(value)
            case .due(let date?): try container.encode(["date": date])
            case .due(nil): try container.encodeNil()
            }
        }
    }

    struct Command: Encodable, Equatable, Sendable {
        /// What is true once Todoist did it.
        enum Result: Equatable, Sendable {
            case project
            case section(list: String, name: String)
            case item(key: String, Item)
            case removed(key: String)
        }

        var type: String
        var uuid = UUID().uuidString
        /// Only for something new. The answer gives the real id for it.
        var temp_id: String?
        var args: [String: Argument]
        var result: Result

        enum CodingKeys: CodingKey { case type, uuid, temp_id, args }
    }

    /// The next things to send, or nothing when the copy is complete. Every task gets one command at a time, and only what
    /// already exists in Todoist is named, so one that fails cannot spoil another.
    func commands(for data: AppData, today: Day) -> [Command] {
        guard let project else {
            guard data.tasks.contains(where: { !$0.isDone }) else { return [] }
            return [Command(type: "project_add", temp_id: UUID().uuidString, args: ["name": .text(Self.projectName)], result: .project)]
        }
        let sections = sectionCommands(data, project)
        guard sections.isEmpty else { return Array(sections.prefix(Self.batch)) }

        var commands: [Command] = []
        var keys: Set<String> = []
        let held = Set((pending ?? []).map(\.key))
        for task in data.tasks {
            let wanted = item(for: task, in: data, today: today)
            keys.insert(task.id)
            if !held.contains(task.id), let command = command(task.id, wanted, project) { commands.append(command) }
            for step in task.steps {
                let key = Self.stepKey(task.id, step.id)
                keys.insert(key)
                guard !task.isDone, !held.contains(task.id), let parent = items[task.id], !parent.isDone else { continue }
                if let command = command(key, Self.item(for: step, of: task), project) { commands.append(command) }
            }
        }
        for (key, item) in items.sorted(by: { $0.key < $1.key }) where !keys.contains(key) {
            // The steps of a deleted task go with it.
            if let parent = item.parent, !keys.contains(parent) { continue }
            commands.append(Command(type: "item_delete", args: ["id": .text(item.remoteID)], result: .removed(key: key)))
        }
        return Array(commands.prefix(Self.batch))
    }

    private func sectionCommands(_ data: AppData, _ project: String) -> [Command] {
        data.lists.compactMap { list in
            let name = Self.content(list.name)
            if let section = sections[list.id] {
                guard section.name != name else { return nil }
                return Command(
                    type: "section_update", args: ["id": .text(section.remoteID), "name": .text(name)],
                    result: .section(list: list.id, name: name))
            }
            guard data.tasks.contains(where: { $0.listID == list.id && !$0.isDone }) else { return nil }
            return Command(
                type: "section_add", temp_id: UUID().uuidString, args: ["name": .text(name), "project_id": .text(project)],
                result: .section(list: list.id, name: name))
        }
    }

    private func command(_ key: String, _ wanted: Item, _ project: String) -> Command? {
        guard let sent = items[key] else {
            return wanted.isDone ? nil : adding(key, wanted, project)
        }
        let id = Argument.text(sent.remoteID)
        var after = sent
        if wanted.isDone != sent.isDone {
            after.isDone = wanted.isDone
            return Command(type: wanted.isDone ? "item_complete" : "item_uncomplete", args: ["id": id], result: .item(key: key, after))
        }
        guard !wanted.isDone else { return nil }
        if wanted.parent == nil, wanted.section != sent.section {
            after.section = wanted.section
            let place = wanted.section.map { ("section_id", $0) } ?? ("project_id", project)
            return Command(type: "item_move", args: ["id": id, place.0: .text(place.1)], result: .item(key: key, after))
        }
        // Only what changed on the phone, so what was written in Todoist beside it stays.
        var args: [String: Argument] = [:]
        if wanted.content != sent.content { args["content"] = .text(wanted.content) }
        if wanted.description != sent.description { args["description"] = .text(wanted.description) }
        if wanted.due != sent.due { args["due"] = .due(wanted.due) }
        if wanted.labels != sent.labels { args["labels"] = .texts(wanted.labels + (sent.extraLabels ?? [])) }
        if wanted.priority != sent.priority { args["priority"] = .number(wanted.priority) }
        guard !args.isEmpty else { return nil }
        args["id"] = id
        after = wanted
        after.remoteID = sent.remoteID
        after.extraLabels = sent.extraLabels
        return Command(type: "item_update", args: args, result: .item(key: key, after))
    }

    private func adding(_ key: String, _ item: Item, _ project: String) -> Command {
        var args: [String: Argument] = [
            "content": .text(item.content), "project_id": .text(project), "priority": .number(item.priority),
            // Otherwise a # or @ in a name is read as a label.
            "auto_parse_labels": .flag(false),
        ]
        if !item.description.isEmpty { args["description"] = .text(item.description) }
        if !item.labels.isEmpty { args["labels"] = .texts(item.labels) }
        if item.due != nil { args["due"] = .due(item.due) }
        if let section = item.section { args["section_id"] = .text(section) }
        if let parent = item.parent.flatMap({ items[$0]?.remoteID }) { args["parent_id"] = .text(parent) }
        return Command(type: "item_add", temp_id: UUID().uuidString, args: args, result: .item(key: key, item))
    }

    /// Forgets what has nothing left to copy. What was done stays in Todoist, also when it is deleted on the phone.
    mutating func tidy(_ data: AppData) {
        let tasks = Set(data.tasks.map(\.id))
        for (key, item) in items where item.parent == nil && item.isDone && !tasks.contains(key) { forget(key) }
        let steps = Set(data.tasks.flatMap { task in task.steps.map { Self.stepKey(task.id, $0.id) } })
        items = items.filter { $0.value.parent == nil || !$0.value.isDone || steps.contains($0.key) }
        let lists = Set(data.lists.map(\.id))
        sections = sections.filter { lists.contains($0.key) }
    }

    mutating func forget(_ key: String) {
        items = items.filter { $0.key != key && $0.value.parent != key }
    }

    // MARK: The answer

    struct Reply: Decodable, Sendable {
        enum Status: Decodable, Equatable, Sendable {
            case done
            case failed(String, isGone: Bool)

            init(from decoder: Decoder) throws {
                if let text = try? decoder.singleValueContainer().decode(String.self) {
                    self = text == "ok" ? .done : .failed(text, isGone: false)
                    return
                }
                struct Failure: Decodable { let error: String?, error_tag: String?, http_code: Int? }
                let failure = try Failure(from: decoder)
                self = .failed(
                    failure.error ?? failure.error_tag ?? "?",
                    isGone: failure.http_code == 404 || failure.error_tag?.hasSuffix("NOT_FOUND") == true)
            }
        }

        var sync_status: [String: Status]
        var temp_id_mapping: [String: String]?
    }

    /// Writes down what Todoist did. Returns the errors that sending again will not solve.
    mutating func apply(_ reply: Reply, to commands: [Command]) -> [String] {
        var problems: [String] = []
        for command in commands {
            switch reply.sync_status[command.uuid] {
            case .done:
                let newID = command.temp_id.flatMap { reply.temp_id_mapping?[$0] }
                // It exists, but under an id that is not known.
                if command.temp_id != nil, newID == nil { isUnsure = true } else { apply(command.result, newID) }
            case .failed(let error, let isGone):
                if isGone, command.temp_id == nil, let key = command.key {
                    // Deleted in Todoist. It is copied again if it is still open on the phone.
                    forget(key)
                } else {
                    isUnsure = true
                    problems.append(error)
                }
            case nil:
                isUnsure = true
                problems.append("אין תשובה")
            }
        }
        return problems
    }

    private mutating func apply(_ result: Command.Result, _ newID: String?) {
        switch result {
        case .project: project = newID
        case .section(let list, let name):
            guard let id = newID ?? sections[list]?.remoteID else { return }
            sections[list] = Section(remoteID: id, name: name)
        case .item(let key, var item):
            if let newID { item.remoteID = newID }
            items[key] = item
            guard item.isDone else { return }
            // Todoist finishes the steps together with their task.
            for (step, value) in items where value.parent == key { items[step]?.isDone = true }
        case .removed(let key): forget(key)
        }
    }

    // MARK: Finding what is already there

    struct Remote: Decodable, Sendable {
        struct Project: Decodable, Sendable { let id: String, name: String, is_deleted: Bool?, is_archived: Bool? }
        struct Section: Decodable, Sendable { let id: String, name: String, project_id: String, is_deleted: Bool?, is_archived: Bool? }
        struct Due: Decodable, Sendable { let date: String }
        struct Item: Decodable, Sendable {
            let id: String, project_id: String, content: String
            let section_id: String?, parent_id: String?, description: String?, due: Due?
            let labels: [String]?, priority: Int?, checked: Bool?, is_deleted: Bool?
        }

        let projects: [Project]
        let sections: [Section]
        let items: [Item]
    }

    /// Connects tasks to copies of them that Todoist already has, by their names, so that nothing is copied twice.
    mutating func adopt(_ remote: Remote, for data: AppData, today: Day) {
        isUnsure = false
        let projects = remote.projects.filter { $0.is_deleted != true && $0.is_archived != true }
        if project == nil || !projects.contains(where: { $0.id == project }) {
            // The first time, another account, or a project that was deleted.
            self = TodoistCopy(project: projects.first { $0.name == Self.projectName }?.id, isUnsure: false, lastCopy: lastCopy)
        }
        guard let project else { return }
        // A section that was deleted in Todoist is made again. Otherwise every new task of its list would be refused.
        let existing = Set(remote.sections.filter { $0.project_id == project && $0.is_deleted != true && $0.is_archived != true }.map(\.id))
        sections = sections.filter { existing.contains($0.value.remoteID) }

        for list in data.lists where sections[list.id] == nil {
            let known = Set(sections.values.map(\.remoteID))
            let found = remote.sections.first {
                $0.project_id == project && $0.is_deleted != true && $0.is_archived != true
                    && $0.name == Self.content(list.name) && !known.contains($0.id)
            }
            if let found { sections[list.id] = Section(remoteID: found.id, name: found.name) }
        }

        let known = Set(items.values.map(\.remoteID))
        var free = remote.items.filter {
            $0.project_id == project && $0.checked != true && $0.is_deleted != true && !known.contains($0.id)
        }
        func take(_ wanted: Item, parent: String?) -> Item? {
            func fits(_ other: Remote.Item) -> Bool { other.parent_id == parent && other.content == wanted.content }
            guard let index = free.firstIndex(where: { fits($0) && $0.section_id == wanted.section }) ?? free.firstIndex(where: fits)
            else { return nil }
            let found = free.remove(at: index)
            var item = Item(found)
            if wanted.parent != nil { (item.section, item.parent) = (nil, wanted.parent) }
            return item
        }
        for task in data.tasks where !task.isDone {
            if items[task.id] == nil { items[task.id] = take(item(for: task, in: data, today: today), parent: nil) }
            guard let parent = items[task.id] else { continue }
            for step in task.steps where !step.isDone && items[Self.stepKey(task.id, step.id)] == nil {
                items[Self.stepKey(task.id, step.id)] = take(Self.item(for: step, of: task), parent: parent.remoteID)
            }
        }
    }
}

extension TodoistCopy.Command {
    /// The task or step that it changes.
    var key: String? {
        switch result {
        case .item(let key, _), .removed(let key): key
        case .project, .section: nil
        }
    }
}

/// The requests to Todoist. The key of the person goes only into the header.
enum TodoistRequest {
    static func read(key: String) -> URLRequest {
        request(["sync_token": "*", "resource_types": #"["projects","sections","items"]"#], key: key)
    }

    /// One task, also when it is finished and so not in the list of the project any more.
    static func task(_ id: String, key: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.todoist.com/api/v1/tasks")!.appending(path: id), timeoutInterval: 30)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        return request
    }

    static func send(_ commands: [TodoistCopy.Command], key: String) throws -> URLRequest {
        request(["commands": String(decoding: try JSONEncoder().encode(commands), as: UTF8.self)], key: key)
    }

    private static func request(_ form: [String: String], key: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.todoist.com/api/v1/sync")!, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        // Everything else is encoded, also a + and the Hebrew letters.
        let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        request.httpBody = Data(form.sorted { $0.key < $1.key }.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: plain) ?? "")"
        }.joined(separator: "&").utf8)
        return request
    }
}
