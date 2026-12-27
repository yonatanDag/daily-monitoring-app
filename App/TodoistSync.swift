import SwiftUI

/// Keeps the copy in Todoist up to date while the app is used. It only reads the tasks.
@MainActor @Observable
final class TodoistSync {
    enum Problem: LocalizedError {
        case key, busy, server(Int), refused(String), unclear

        var errorDescription: String? {
            switch self {
            case .key: "Todoist לא קיבל את המפתח. כדאי לנתק ולחבר עם מפתח חדש."
            case .busy: "היו יותר מדי פניות ל-Todoist. ההעתקה תמשיך בפעם הבאה."
            case .server(let code): "ל-Todoist יש תקלה (\(code)). ההעתקה תמשיך בפעם הבאה."
            case .refused(let text): "Todoist לא קיבל חלק מהמשימות: \(text)"
            case .unclear: "ההעתקה לא הושלמה. היא תמשיך בפעם הבאה."
            }
        }
    }

    private(set) var isOn: Bool
    private(set) var isWorking = false
    private(set) var problem: String?
    private(set) var copy: TodoistCopy

    /// The newest tasks, or nil when they could not be read. Then nothing may be sent.
    @ObservationIgnored var newest: () -> (data: AppData, today: Day)? = { nil }
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var time = UIBackgroundTaskIdentifier.invalid

    private static let file = URL.applicationSupportDirectory.appending(path: "todoist-copy.json")
    /// Keeps nothing on the disk.
    private static let session = URLSession(configuration: .ephemeral)

    init(isDemo: Bool = false) {
        isOn = !isDemo && TodoistKey.load() != nil
        // Without this file the tasks are found again in Todoist by their names.
        copy = isDemo ? TodoistCopy() : (try? JSONDecoder().decode(TodoistCopy.self, from: Data(contentsOf: Self.file))) ?? TodoistCopy()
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

    /// - Parameter delay: waits for more changes, so that a few of them go together.
    func start(after delay: Duration = .zero) {
        // The work reads the newest tasks each time, so it takes a change of now as well.
        guard isOn, !isWorking else { return }
        work?.cancel()
        work = Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            await self?.run()
        }
    }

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
            result = "אין חיבור ל-Todoist. ההעתקה תמשיך בפעם הבאה."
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
            if copy.isUnsure {
                guard reads < 2 else { throw Problem.unclear }
                reads += 1
                let remote = try await answer(TodoistCopy.Remote.self, to: TodoistRequest.read(key: key))
                copy.adopt(remote, for: data, today: today)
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

/// The key of the person's Todoist account, in the Keychain of this phone. Never in a file, a backup or a log.
enum TodoistKey {
    private static var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "todoist", kSecAttrAccount: "key"]
    }

    static func load() -> String? {
        var result: CFTypeRef?
        let search = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ key: String) -> Bool {
        delete()
        let item = query.merging([
            kSecValueData: Data(key.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        SecItemDelete(query as CFDictionary)
    }
}

/// Connects to Todoist, and shows how the copy is doing.
struct TodoistScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var disconnects = false

    private var todoist: TodoistSync { model.todoist }

    var body: some View {
        List {
            if todoist.isOn { connected } else { connecting }
        }
        .tint(Color.accent)
        .navigationTitle("העתקה ל-Todoist")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("סגירה") { dismiss() } }
        }
    }

    @ViewBuilder private var connecting: some View {
        Section {
            Link("פתיחת הדף של המפתח", destination: URL(string: "https://app.todoist.com/app/settings/integrations/developer")!)
            SecureField("מפתח", text: $key)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            PasteButton(payloadType: String.self) { texts in
                Task { @MainActor in key = texts.first ?? "" }
            }
            Button("חיבור") {
                todoist.connect(key)
                key = ""
            }
            .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            problem
        } header: { SectionTitle(text: "חיבור") } footer: {
            Text("ב-Todoist, תחת Settings, ‏Integrations, ‏Developer, לוחצים על Copy API token ומדביקים כאן. המפתח פותח את כל החשבון ב-Todoist, ולכן לא שולחים אותו לאף אחד. הוא נשמר רק בטלפון הזה, ולא נכנס לגיבוי.")
        }
        about
    }

    @ViewBuilder private var connected: some View {
        Section {
            LabeledContent("הועתקו", value: "\(todoist.copy.openCount(model.data)) מתוך \(model.data.tasks.count { !$0.isDone })")
            if let last = todoist.copy.lastCopy {
                LabeledContent("עדכון אחרון", value: last.formatted(date: .abbreviated, time: .shortened))
            }
            Button(todoist.isWorking ? "מעתיק..." : "העתקה עכשיו") { todoist.start() }
                .disabled(todoist.isWorking)
            problem
        } header: { SectionTitle(text: "משימות פתוחות") }
        about
        Section {
            Button("ניתוק", role: .destructive) { disconnects = true }
                .confirmationDialog("לנתק את Todoist?", isPresented: $disconnects, titleVisibility: .visible) {
                    Button("ניתוק", role: .destructive) { todoist.disconnect() }
                } message: {
                    Text("המפתח יימחק מהטלפון. המשימות בטלפון והעותק ב-Todoist יישארו.")
                }
        }
    }

    private var about: some View {
        Section {
            Text("המשימות הפתוחות מועתקות לפרויקט \"\(TodoistCopy.projectName)\" ב-Todoist, כדי שסוכן יוכל לקרוא אותן. ההעתקה היא בכיוון אחד: שינוי ב-Todoist לא מגיע לאפליקציה. היא קורית לבד כשפותחים את האפליקציה, משנים משימה או יוצאים ממנה.")
                .font(.footnote)
                .foregroundStyle(Color.secondText)
        }
    }

    @ViewBuilder private var problem: some View {
        if let text = todoist.problem {
            Text(text).font(.footnote).foregroundStyle(Color.delete)
        }
    }
}
