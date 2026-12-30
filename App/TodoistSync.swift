import SwiftUI

/// Keeps the tasks here and in Todoist alike: takes what others changed there, and then sends what changed here.
@MainActor @Observable
final class TodoistSync {
    enum Problem: LocalizedError {
        case key, busy, server(Int), refused(String), unclear, backup

        var errorDescription: String? {
            switch self {
            case .key: "Todoist לא קיבל את המפתח. כדאי לנתק ולחבר עם מפתח חדש."
            case .busy: "היו יותר מדי פניות ל-Todoist. הסנכרון ימשיך בפעם הבאה."
            case .server(let code): "ל-Todoist יש תקלה (\(code)). הסנכרון ימשיך בפעם הבאה."
            case .refused(let text): "Todoist לא קיבל חלק מהמשימות: \(text)"
            case .unclear: "הסנכרון לא הושלם. הוא ימשיך בפעם הבאה."
            case .backup: "לא נשמר גיבוי, ולכן לא נקראו שינויים מ-Todoist."
            }
        }
    }

    private(set) var isOn: Bool
    private(set) var isWorking = false
    private(set) var problem: String?
    private(set) var copy: TodoistCopy
    /// What came from Todoist, the newest first.
    private(set) var changes: [OutsideChange]
    /// How many of them the person did not see yet.
    private(set) var unseen = UserDefaults.standard.integer(forKey: "todoistUnseen")

    /// The newest tasks, or nil when they could not be read. Then nothing may be sent.
    @ObservationIgnored var newest: () -> (data: AppData, today: Day)? = { nil }
    /// Changes the saved tasks. False when that did not work.
    @ObservationIgnored var change: (_ change: (inout AppData) -> Void) -> Bool = { _ in false }
    @ObservationIgnored private var wantsRead = true
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var time = UIBackgroundTaskIdentifier.invalid

    private static let file = URL.applicationSupportDirectory.appending(path: "todoist-copy.json")
    private static let changesFile = URL.applicationSupportDirectory.appending(path: "todoist-changes.json")
    /// All tasks as they were before the first changes from Todoist.
    static let backupFile = URL.applicationSupportDirectory.appending(path: "Tasks before Todoist.json")
    private static let kept = 50
    /// Keeps nothing on the disk.
    private static let session = URLSession(configuration: .ephemeral)

    init(isDemo: Bool = false) {
        isOn = !isDemo && TodoistKey.load() != nil
        // Without this file the tasks are found again in Todoist by their names.
        copy = isDemo ? TodoistCopy() : (try? JSONDecoder().decode(TodoistCopy.self, from: Data(contentsOf: Self.file))) ?? TodoistCopy()
        changes = isDemo ? [] : (try? JSONDecoder().decode([OutsideChange].self, from: Data(contentsOf: Self.changesFile))) ?? []
        if isDemo { unseen = 0 }
    }

    func connect(_ text: String) {
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        guard TodoistKey.save(key) else {
            problem = "המפתח לא נשמר בטלפון. כדאי לנסות שוב."
            return
        }
        // It may be another account.
        copy.isUnsure = true
        (isOn, problem) = (true, nil)
        start()
    }

    /// The copy in Todoist stays, and connecting again goes on with it.
    func disconnect() {
        work?.cancel()
        work = nil
        endTime()
        TodoistKey.delete()
        (isOn, isWorking, problem) = (false, false, nil)
    }

    /// - Parameters:
    ///   - delay: waits for more changes, so that a few of them go together.
    ///   - reads: also looks for changes that others made.
    func start(after delay: Duration = .zero, reads: Bool = false) {
        if reads { wantsRead = true }
        // The work reads the newest tasks each time, so it takes a change of now as well.
        guard isOn, !isWorking else { return }
        work?.cancel()
        work = Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            await self?.run()
        }
    }

    /// Returns when everything is taken and sent.
    func finish() async { await work?.value }

    private func run() async {
        // An empty phone has nothing to copy, and nothing to take away.
        guard let key = TodoistKey.load(), newest() != nil else { return }
        isWorking = true
        // Leaving the app must not cut it off.
        time = UIApplication.shared.beginBackgroundTask { [weak self] in self?.endTime() }
        var result: String?
        do {
            try await send(key)
        } catch let error as URLError where error.code != .cancelled {
            result = "אין חיבור ל-Todoist. הסנכרון ימשיך בפעם הבאה."
        } catch {
            result = error.localizedDescription
        }
        // After a disconnect there is nothing left to say, and another work may have started.
        guard !Task.isCancelled else { return }
        problem = result
        isWorking = false
        endTime()
    }

    private func send(_ key: String) async throws {
        var reads = 0
        while let (data, today) = newest() {
            // Nothing is sent before the first reading, or it would cover what others changed.
            if copy.isUnsure || wantsRead || copy.hasRead != true {
                guard reads < 2 else { throw Problem.unclear }
                reads += 1
                let remote = try await answer(TodoistCopy.Remote.self, to: TodoistRequest.read(key: key))
                if copy.isUnsure { copy.adopt(remote, for: data, today: today) }
                try await take(remote, key)
                wantsRead = false
                // The tasks may be other ones now.
                continue
            }
            copy.tidy(data)
            let commands = copy.commands(for: data, today: today)
            if commands.isEmpty {
                copy.lastCopy = .now
                try save()
                return
            }
            // Written first. If the answer is lost, Todoist is read before anything is sent again.
            copy.isUnsure = true
            try save()
            let reply = try await answer(TodoistCopy.Reply.self, to: TodoistRequest.send(commands, key: key))
            copy.isUnsure = false
            let problems = copy.apply(reply, to: commands)
            try save()
            if let first = problems.first { throw Problem.refused(first) }
        }
    }

    /// Takes what others changed. What needs a decision waits for the person.
    private func take(_ remote: TodoistCopy.Remote, _ key: String) async throws {
        guard let old = newest()?.data else { return }
        let missing = copy.missing(remote, old)
        let completed = try await finished(missing, key)
        // The person may have changed something in the meantime.
        guard let (data, today) = newest() else { return }
        guard Set(copy.missing(remote, data)).isSubset(of: missing) else { throw Problem.unclear }
        if copy.hasRead != true {
            do { try TaskStore.encode(data).write(to: Self.backupFile, options: .atomic) } catch { throw Problem.backup }
        }
        let found = copy.incoming(remote, completed: completed, data: data, today: today)
        copy.pending = found.filter { $0.reason != nil }
        for one in found where one.reason == nil {
            guard accept(one) else { throw Problem.unclear }
        }
        copy.hasRead = true
        try save()
    }

    private func finished(_ ids: [String], _ key: String) async throws -> [String: Date] {
        var dates: [String: Date] = [:]
        for id in ids {
            do {
                dates[id] = try await answer(TodoistTask.self, to: TodoistRequest.task(id, key: key)).finished
            } catch Problem.server(404) {
                // Deleted. The person is asked about it.
            }
        }
        return dates
    }

    /// Puts one change into the tasks on the phone, and writes down what it did.
    @discardableResult
    func accept(_ incoming: TodoistCopy.Incoming) -> Bool {
        guard let today = newest()?.today else { return false }
        var new = copy
        var before: TaskItem?, after: TaskItem?
        let isSaved = change { data in
            new = copy
            before = data.task(incoming.key)
            new.take(incoming, into: &data, today: today)
            after = data.task(incoming.key)
        }
        guard isSaved else { return false }
        copy = new
        if before != after {
            changes.insert(OutsideChange(date: .now, before: before, after: after), at: 0)
            changes = Array(changes.prefix(Self.kept))
            setUnseen(unseen + 1)
        }
        saveAll()
        return true
    }

    func refuse(_ incoming: TodoistCopy.Incoming) {
        copy.refuse(incoming)
        saveAll()
        start()
    }

    func undo(_ one: OutsideChange) {
        guard let index = changes.firstIndex(where: { $0.id == one.id }), change({ one.undo(in: &$0) }) else { return }
        changes[index].isUndone = true
        saveAll()
        start()
    }

    func markSeen() { if unseen != 0 { setUnseen(0) } }

    var waitingCount: Int { copy.pending?.count ?? 0 }

    private func setUnseen(_ count: Int) {
        unseen = count
        UserDefaults.standard.set(count, forKey: "todoistUnseen")
    }

    /// The tasks were replaced by a backup.
    func restored(_ data: AppData) {
        guard isOn else { return }
        // An answer that is still on its way belongs to the tasks from before.
        work?.cancel()
        isWorking = false
        endTime()
        copy.restored(data)
        saveAll()
        start(reads: true)
    }

    #if DEBUG
    func show(_ copy: TodoistCopy, _ changes: [OutsideChange]) { (self.copy, self.changes, unseen, isOn) = (copy, changes, changes.count, true) }
    #endif

    private func saveAll() {
        do {
            try save()
            try JSONEncoder().encode(changes).write(to: Self.changesFile, options: .atomic)
        } catch { problem = error.localizedDescription }
    }

    private func answer<T: Decodable & Sendable>(_ type: T.Type, to request: URLRequest) async throws -> T {
        let (content, response) = try await Self.session.data(for: request)
        try Task.checkCancellation()
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return try JSONDecoder().decode(type, from: content)
        case 401, 403: throw Problem.key
        case 429: throw Problem.busy
        case let code: throw Problem.server(code)
        }
    }

    private func save() throws {
        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(copy).write(to: Self.file, options: .atomic)
    }

    private func endTime() {
        guard time != .invalid else { return }
        UIApplication.shared.endBackgroundTask(time)
        time = .invalid
    }
}
