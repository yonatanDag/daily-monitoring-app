import SwiftUI
import WidgetKit

/// What the screens show, and the only way for them to change it.
@MainActor @Observable
final class AppModel {
    enum Tab { case week, lists, settings }

    enum Sheet: Identifiable, Hashable {
        case add
        case task(String)
        case plan
        case widget
        case guide
        case paste
        case export
        case todoist
        /// What others changed in Todoist.
        case changes
        /// Chooses when to check a task that waits.
        case check(String)

        var id: Self { self }
    }

    typealias ListFilter = WidgetContent.Lists

    /// A screen inside "רשימות".
    enum ListPage: Hashable {
        case tasks(ListFilter)
        case waiting
    }

    struct Toast: Identifiable {
        let id = UUID()
        let text: String
        var undo: (@MainActor () -> Void)?
    }

    private(set) var data = AppData()
    private(set) var today: Day
    /// Tasks ticked a moment ago. They stay in place so the tick can be seen.
    private(set) var justDone: Set<String> = []
    private(set) var problem: String?
    /// True when notifications are turned off for this app in the settings of the iPhone.
    private(set) var remindersBlocked = false
    /// Why the last backup that the app made by itself did not work.
    private(set) var backupProblem: String?

    /// From the signature of the installed app. The demo sets its own.
    var signedUntil = Renewal.installedUntil()
    private(set) var renewedOn = UserDefaults.standard.string(forKey: "renewedOn").flatMap(Day.init(iso:))

    var tab = Tab.week
    var week: Day
    var selectedDay: Day?
    var filter = ListFilter.all
    /// Open list screens.
    var listPath: [ListPage] = []
    var sheet: Sheet?
    var toast: Toast?

    let todoist: TodoistSync
    private let store: TaskStore
    private let clock: () -> Date
    @ObservationIgnored private var reminderWork: Task<Void, Never>?
    @ObservationIgnored private var backupWork: Task<Void, Never>?
    @ObservationIgnored private var backedUp: AppData?
    @ObservationIgnored private var backupTime = UIBackgroundTaskIdentifier.invalid
    @ObservationIgnored private var lockScreenWork: Task<Void, Never>?

    init(store: TaskStore, isDemo: Bool = false, clock: @escaping () -> Date = { .now }) {
        self.store = store
        todoist = TodoistSync(isDemo: isDemo)
        self.clock = clock
        today = Day(clock())
        week = Day(clock()).weekStart
        reload()
        todoist.newest = { [weak self] in
            // Without the shared folder, or with nothing at all, the tasks are missing and not deleted.
            // Then the copy in Todoist must stay as it is.
            guard let self, self.problem == nil, self.isShared, !self.data.tasks.isEmpty else { return nil }
            return (self.data, self.today)
        }
        todoist.change = { [weak self] change in
            guard let self else { return false }
            return self.save(asks: false) { try self.store.update(change) }
        }
    }

    static func launch() -> AppModel {
        #if DEBUG
        if let demo = Demo.model() { return demo }
        #endif
        let model = AppModel(store: .current())
        // This may be a new installation, with a new signature.
        model.shareRenewal()
        return model
    }

    /// Saves a backup by itself when something changed, on a new day, or in a folder that was just chosen.
    func backUp(isNewFolder: Bool = false) {
        guard AutoBackup.isOn, problem == nil, !data.tasks.isEmpty, backupWork == nil else { return }
        let settings = UserDefaults.standard
        guard isNewFolder || data != backedUp || settings.string(forKey: "lastBackup") != today.iso else { return }
        // Leaving the app must not cut it off.
        backupTime = UIApplication.shared.beginBackgroundTask { [weak self] in self?.endBackupTime() }
        backupWork = Task { [data, today] in
            // iCloud Drive can be slow, so not on the main thread.
            let error = await Task.detached { () -> String? in
                do {
                    try AutoBackup.save(data, on: today)
                    return nil
                } catch {
                    return error.localizedDescription
                }
            }.value
            self.backupProblem = error
            if error == nil {
                self.backedUp = data
                settings.set(today.iso, forKey: "lastBackup")
            }
            self.backupWork = nil
            self.endBackupTime()
        }
    }

    private func endBackupTime() {
        guard backupTime != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backupTime)
        backupTime = .invalid
    }

    var isShared: Bool { store.isShared }
    var now: ClockTime { ClockTime(clock()) }

    var plan: WeekPlan {
        WeekPlan(tasks: data.tasks.filter(matchesFilter), week: week, today: today, keeping: justDone)
    }

    /// What is left to do, so without the tasks that wait for an answer.
    var openTasks: [TaskItem] {
        data.tasks.filter { !$0.isDone && !$0.isAway(on: today) }
    }

    var waitingTasks: [TaskItem] {
        data.waitingTasks(today: today, keeping: justDone)
    }

    /// Everything without an answer, first what came back to today to be checked.
    var unanswered: [TaskItem] {
        data.tasks.filter { $0.needsCheck(on: today) } + data.waitingTasks(today: today)
    }

    func listName(_ id: String?) -> String { data.listName(id) }

    func open(in lists: ListFilter, order: ListOrder = .byDate) -> [TaskItem] {
        data.openTasks(in: lists, order: order, today: today, keeping: justDone)
    }

    /// Open tasks first, then the done ones.
    func search(_ text: String) -> (open: [TaskItem], done: [TaskItem]) {
        let found = data.search(text).sorted(by: WeekPlan.order)
        func isOpen(_ task: TaskItem) -> Bool { !task.isDone || justDone.contains(task.id) }
        return (found.filter(isOpen), found.filter { !isOpen($0) })
    }

    func done(inList id: String?) -> [TaskItem] {
        data.tasks
            .filter { $0.listID == id && $0.isDone && !justDone.contains($0.id) }
            .sorted { ($0.doneOn ?? today, $0.createdAt) > ($1.doneOn ?? today, $1.createdAt) }
            // The search finds the older ones.
            .prefix(50).map(\.self)
    }

    /// This week's tasks first, then all the others.
    var tasksForWidget: [TaskItem] {
        let week = WeekPlan(tasks: data.tasks, week: today, today: today).open
        let ids = Set(week.map(\.id))
        return week + openTasks.filter { !ids.contains($0.id) }.sorted(by: WeekPlan.order)
    }

    /// The general list shows only when something is in it.
    var visibleLists: [String?] {
        let hasGeneral = data.tasks.contains { $0.listID == nil }
        return (hasGeneral ? [nil] : []) + data.lists.map(\.id)
    }

    // MARK: Changes

    /// The widget may have changed the tasks, and the day may be a new one.
    func reload() {
        let newToday = Day(clock())
        if newToday != today {
            if week == today.weekStart { week = newToday.weekStart }
            selectedDay = nil
            today = newToday
        }
        do {
            // Most openings change nothing, and then nothing has to be drawn again.
            var saved = try store.load()
            // After midnight a repeating task goes on, and its passed day can still be ticked.
            if saved.rolled(to: today) != saved { saved = try store.update { [today] in $0.roll(to: today) } }
            if saved != data { data = saved }
            problem = nil
            syncReminders(asks: false)
        } catch {
            problem = "לא ניתן לקרוא את המשימות. \(error.localizedDescription)"
        }
    }

    @discardableResult
    func update(_ change: (inout AppData) -> Void) -> Bool {
        save { try store.update(change) }
    }

    /// - Parameter asks: may ask for the permission to notify.
    private func save(asks: Bool = true, _ work: () throws -> AppData) -> Bool {
        do {
            let updated = try work()
            withAnimation(.snappy) {
                data = updated
                problem = nil
                if case .only(let id) = filter, id != nil, updated.list(id) == nil { filter = .all }
            }
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.tasks)
            syncReminders(asks: asks)
            todoist.start(after: .seconds(4))
            return true
        } catch {
            problem = "השינוי לא נשמר. \(error.localizedDescription)"
            return false
        }
    }

    /// One after the other, so an older state cannot overwrite a newer one.
    private func syncReminders(asks: Bool) {
        let previous = reminderWork
        reminderWork = Task { [weak self] in
            await previous?.value
            guard let data = self?.data else { return }
            let isAllowed = await Reminders.sync(data, asks: asks)
            self?.remindersBlocked = !isAllowed
            guard let self else { return }
            await Renewal.sync(end: self.renewalEnd)
        }
        syncLockScreen()
    }

    func syncLockScreen() {
        let previous = lockScreenWork
        lockScreenWork = Task { [weak self] in
            await previous?.value
            guard let self, self.problem == nil else { return }
            await LockScreen.sync(self.data, today: self.today, canStart: UIApplication.shared.applicationState == .active)
        }
    }

    func toggle(_ task: TaskItem) {
        guard let before = data.task(task.id) else { return }
        guard !before.isDone else {
            justDone.remove(task.id)
            update { [today] in $0.reopen(task.id, today: today) }
            return
        }
        justDone.insert(task.id)
        // The date on the screen, also when midnight passed since it was drawn.
        let expected = before.repeats == nil ? nil : before.schedule
        guard update({ [today] in $0.finish(task.id, today: today, expected: expected) }) else {
            justDone.remove(task.id)
            return
        }
        show(before.repeats == nil ? "בוצע" : "בוצע. המשימה עברה למועד הבא", undoTo: before)
        Task {
            try? await Task.sleep(for: .seconds(0.7))
            withAnimation(.snappy) { _ = justDone.remove(task.id) }
        }
    }

    /// Ticks a passed day of a repeating task. The one of today stays open.
    func finish(_ task: TaskItem, missed day: Day) {
        guard let before = data.task(task.id) else { return }
        guard update({ [today] in $0.finish(task.id, today: today, expected: .day(day)) }) else { return }
        show("בוצע, נרשם על \(day == today - 1 ? "אתמול" : HebrewText.dayAndMonth(day))", undoTo: before)
    }

    func reopen(_ entry: WeekPlan.DoneEntry) {
        guard let before = data.task(entry.task.id) else { return }
        guard entry.isOccurrence else {
            update { [today] in $0.reopen(entry.task.id, today: today) }
            return
        }
        if update({ [today] in $0.reopen(entry.task.id, occurrence: entry.day, today: today) }) {
            show("הסימון בוטל", undoTo: before)
        }
    }

    func moveToTomorrow(_ task: TaskItem) {
        guard let before = data.task(task.id) else { return }
        if update({ [today] in $0.moveToTomorrow(task.id, today: today) }) {
            show("עבר למחר", undoTo: before)
        }
    }

    func startWaiting(_ task: TaskItem) {
        guard let before = data.task(task.id) else { return }
        if update({ [today] in $0.startWaiting(task.id, today: today) }) { show("מחכה לתשובה", undoTo: before) }
    }

    func gotAnswer(_ task: TaskItem) {
        guard let before = data.task(task.id) else { return }
        if update({ $0.gotAnswer(task.id) }), let after = data.task(task.id) { show(backText(after), undoTo: before) }
    }

    /// Says where a task went, because it may have no day.
    func backText(_ task: TaskItem) -> String {
        let place = switch task.schedule {
        case .unplanned: "רשימה \(listName(task.listID))"
        case .day(let day): HebrewText.name(max(day, today), today: today)
        case .week(let start): HebrewText.weekName(max(start, today.weekStart), today: today)
        }
        return "המשימה חזרה ל\(place)"
    }

    func checkAgain(_ task: TaskItem, on day: Day) -> Bool {
        guard let before = data.task(task.id), update({ $0.checkAgain(task.id, on: day) }) else { return false }
        show("לבדוק שוב: \(HebrewText.name(day, today: today))", undoTo: before)
        return true
    }

    func askedAgain(_ task: TaskItem) {
        guard let before = data.task(task.id) else { return }
        if update({ [today] in $0.askedAgain(task.id, today: today) }) { show("הספירה התחילה מחדש", undoTo: before) }
    }

    /// Copies the message that asks an agent whether the answers came.
    func copyCheck(_ tasks: [TaskItem]) {
        copyForAgent(AgentMessage.check(tasks, data: data, today: today))
    }

    func copyForAgent(_ message: String) {
        UIPasteboard.general.string = message
        toast = Toast(text: "ההודעה הועתקה. אפשר להדביק אצל הסוכן")
    }

    func delete(_ task: TaskItem) {
        guard let before = data.task(task.id) else { return }
        if update({ $0.tasks.removeAll { $0.id == task.id } }) {
            show("המשימה נמחקה", undoTo: before)
        }
    }

    func add(_ task: TaskItem) -> Bool {
        guard update({ $0.tasks.append(task) }) else { return false }
        let place = switch task.schedule {
        case .unplanned: "לרשימה \(listName(task.listID))"
        case .day(let day): "ל\(HebrewText.name(day, today: today))"
        case .week(let start): "ל\(HebrewText.weekName(start, today: today))"
        }
        toast = Toast(text: "נוסף \(place)") { [weak self] in
            self?.update { $0.tasks.removeAll { $0.id == task.id } }
        }
        return true
    }

    func add(_ pasted: PastedTasks, to listID: String?, importance: Int?) -> Bool {
        let before = data
        guard update({ $0.add(pasted, to: listID, importance: importance) }) else { return false }
        let newTasks = Set(data.tasks.map(\.id)).subtracting(before.tasks.map(\.id))
        let newLists = Set(data.lists.map(\.id)).subtracting(before.lists.map(\.id))
        let changed = before.tasks.filter { data.task($0.id) != $0 }
        let added = newTasks.count == 1 ? "נוספה משימה אחת" : "נוספו \(newTasks.count) משימות"
        toast = Toast(text: changed.isEmpty ? added : "נוספו \(newTasks.count), עודכנו \(changed.count)") { [weak self] in
            self?.update { data in
                for task in changed { data.restore(task) }
                data.tasks.removeAll { newTasks.contains($0.id) }
                for id in newLists { data.deleteList(id) }
            }
        }
        return true
    }

    /// Puts a backup in place of everything.
    func replaceAll(with backup: AppData) -> Bool {
        var undo: (@MainActor () -> Void)?
        if problem == nil {
            let old = data
            undo = { [weak self] in
                if self?.update({ $0 = old }) == true { self?.todoist.restored(old) }
            }
        }
        let isSaved = save {
            try store.replace(with: backup)
            return backup
        }
        guard isSaved else { return false }
        todoist.restored(backup)
        listPath = []
        toast = Toast(text: "הגיבוי שוחזר", undo: undo)
        return true
    }

    func show(_ text: String, undoTo task: TaskItem) {
        toast = Toast(text: text) { [weak self] in
            self?.justDone.remove(task.id)
            self?.update { $0.restore(task) }
        }
    }

    /// iOS opened the app for a moment in the background.
    func refresh() async {
        reload()
        todoist.start(reads: true)
        await todoist.finish()
        await reminderWork?.value
        await lockScreenWork?.value
    }

    // MARK: Renewal

    var renewalEnd: Day? { Renewal.end(signedUntil: signedUntil, renewedOn: renewedOn) }

    /// The person says that the app was renewed.
    func renewed() async {
        reload()
        let before = renewedOn
        setRenewed(today)
        if let end = renewalEnd {
            toast = Toast(text: "החידוש נרשם, עד \(HebrewText.dayAndMonth(end))") { [weak self] in self?.setRenewed(before) }
        }
        await reminderWork?.value
    }

    private func setRenewed(_ day: Day?) {
        renewedOn = day
        UserDefaults.standard.set(day?.iso, forKey: "renewedOn")
        shareRenewal()
        syncReminders(asks: false)
    }

    /// For the circle on the Lock Screen.
    private func shareRenewal() {
        Renewal.share(end: renewalEnd)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.renewal)
    }

    func showRenewal() {
        (sheet, tab) = (nil, .settings)
    }

    // MARK: Moving around

    func open(_ url: URL) {
        if let id = TaskLink.taskID(url) {
            openTask(id)
        } else if TaskLink.isAdd(url) {
            reload()
            showWeek(today.weekStart)
            (tab, filter, sheet) = (.week, .all, .add)
        } else if TaskLink.isWaiting(url) {
            showWaiting()
        } else if Renewal.isShow(url) {
            showRenewal()
        }
    }

    func showWaiting() {
        reload()
        (sheet, tab, listPath) = (nil, .lists, [.waiting])
    }

    func openTask(_ id: String) {
        reload()
        if data.task(id) != nil { sheet = .task(id) }
    }

    /// An answer to a reminder without opening the app. Returns after everything is saved and planned.
    func answer(_ answer: Reminders.Answer, to reminderID: String) async {
        reload()
        guard let id = Reminders.taskID(reminderID), !Reminders.isOver(reminderID, data, today: today) else { return }
        // A reminder of yesterday speaks of yesterday.
        let missed = Reminders.day(reminderID).flatMap { day in
            data.task(id)?.missedDays(on: today).contains(day) == true ? day : nil
        }
        switch answer {
        case .done: update { [today] in $0.finish(id, today: today, expected: missed.map { .day($0) }) }
        // The day after yesterday is today, and the task is there already.
        case .tomorrow where missed != nil: break
        case .tomorrow: update { [today] in $0.moveToTomorrow(id, today: today) }
        case .later: await Reminders.repeatLater(reminderID, data)
        }
        await reminderWork?.value
        await lockScreenWork?.value
    }

    func select(_ newTab: Tab) {
        if tab == newTab {
            // A second tap returns to the start of the tab.
            showWeek(today.weekStart)
            listPath = []
        }
        tab = newTab
    }

    func showWeek(_ start: Day) {
        withAnimation(.snappy) {
            week = start
            selectedDay = nil
        }
    }

    /// Where a new task goes when the text says nothing about it.
    var newTaskSchedule: Schedule {
        guard tab != .lists else { return .unplanned }
        if let selectedDay, selectedDay >= today { return .day(selectedDay) }
        return .week(max(week, today.weekStart))
    }

    var newTaskList: String? {
        if tab == .lists {
            if case .tasks(.only(let id))? = listPath.last { return id }
        } else if case .only(let id) = filter {
            return id
        }
        return nil
    }

    private func matchesFilter(_ task: TaskItem) -> Bool {
        switch filter {
        case .all: true
        case .only(let id): task.listID == id
        }
    }
}
