#if DEBUG
import Foundation

/// Invented tasks on a fixed day, for the screenshots of the build: `-demo week`.
@MainActor
enum Demo {
    private static let screen = UserDefaults.standard.string(forKey: "demo")

    static var showsWidgets: Bool { ["widgets", "lock", "waitwidgets"].contains(screen) }
    static var showsLockScreen: Bool { screen == "lock" }
    static var searchText: String { screen == "search" ? "ספר" : "" }
    static var quickText: String { screen == "add" ? "להזמין שולחן מחר ב-10:00 חשיבות 4" : "" }

    static var arranges: Bool { screen == "arrange" }

    static func model() -> AppModel? {
        guard let screen else { return nil }
        let folder = FileManager.default.temporaryDirectory.appending(path: "demo")
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let today = Day(year: 2026, month: 12, day: 24)
        let store = TaskStore(folder: folder)
        _ = try? store.update { data in
            if screen != "empty" { data = sample(today, allDone: screen == "done") }
        }
        let settings = UserDefaults.standard
        settings.set(screen == "bylist", forKey: "weekByList")
        settings.set(screen == "week" ? 0 : 99, forKey: "tip")
        settings.set(screen == "bylist" ? (today - 8).iso : today.iso, forKey: "lastBackup")

        let noon = today.date()
        let model = AppModel(store: store, isDemo: true, clock: { noon })
        switch screen {
        case "lists", "search": model.tab = .lists
        case "settings": (model.tab, model.signedUntil) = (.settings, today + 3)
        case "paste": model.sheet = .paste
        case "export": model.sheet = .export
        case "todoist": model.sheet = .todoist
        case "changes", "card": showChanges(model, today)
        case "guide": model.sheet = .guide
        case "list", "arrange": (model.tab, model.listPath) = (.lists, [.tasks(.only("home"))])
        case "all": (model.tab, model.listPath) = (.lists, [.tasks(.all)])
        case "day": model.selectedDay = today - 2
        case "missed": model.selectedDay = today - 3
        case "add": model.sheet = .add
        case "choose": model.sheet = .widget
        case "waiting": (model.tab, model.listPath) = (.lists, [.waiting])
        case "waittask": model.sheet = .task("roof")
        case "check": model.sheet = .check("roof")
        case "task": model.sheet = .task("table")
        default: break
        }
        return model
    }

    /// Invented changes, as if an agent made them in Todoist.
    private static func showChanges(_ model: AppModel, _ today: Day) {
        var copy = TodoistCopy(project: "p", isUnsure: false, hasRead: true)
        for task in model.data.tasks {
            copy.items[task.id] = copy.item(for: task, in: model.data, today: today)
            copy.items[task.id]?.remoteID = task.id
        }
        if screen == "changes", let boxes = copy.items["boxes"], let gift = copy.items["gift"] {
            copy.pending = [
                .init(key: "boxes", state: .done, item: boxes, completedAt: today.date(), reason: .first),
                .init(key: "gift", state: .gone, item: gift, reason: .deleted),
            ]
        }
        let after = model.data.task("table")
        var before = after
        before?.schedule = .day(today - 1)
        before?.importance = 3
        let new = TaskItem(title: "לברר מחיר של אוהל", listID: "trip", schedule: .day(today + 1), importance: 3)
        model.todoist.show(copy, [
            OutsideChange(date: today.date(), before: before, after: after),
            OutsideChange(date: today.date(), before: nil, after: new, isUndone: true),
        ])
        if screen == "changes" { model.sheet = .changes }
    }

    private static func sample(_ today: Day, allDone: Bool) -> AppData {
        func task(_ id: String, _ title: String, _ list: String?, _ schedule: Schedule, _ hour: Int? = nil, done: Day? = nil) -> TaskItem {
            TaskItem(
                id: id, title: title, listID: list, schedule: schedule,
                time: hour.flatMap { ClockTime(hour: $0, minute: 30) },
                isDone: done != nil || allDone, doneOn: done ?? (allDone ? today : nil))
        }
        let week = Schedule.week(today.weekStart)
        var data = AppData(lists: [
            TaskList(id: "home", name: "בית", color: 0),
            TaskList(id: "garden", name: "גינה", color: 1),
            TaskList(id: "books", name: "ספרים", color: 2),
            TaskList(id: "trip", name: "טיול לצפון", color: 3),
        ])
        data.tasks = [
            task("table", "להזמין שולחן במסעדה (4 אנשים)", "home", .day(today), 18),
            task("plants", "להשקות את העציצים", "garden", .day(today), 20),
            task("readme", "לקרוא את ה-README עד 10:00", "books", .day(today + 1)),
            task("novel", "Chapter 3 of the novel", "books", .day(today + 1)),
            task("map", "לבחור מסלול הליכה ולבדוק מה מזג האוויר הצפוי בסוף השבוע", "trip", .day(today + 2)),
            task("boxes", "לסדר את הארגזים במחסן", "home", week),
            task("seeds", "לקנות זרעים", "garden", week),
            task("gift", "רעיון למתנה", nil, week),
            task("old1", "להחליף נורה", "home", .day(today - 4), done: today - 4),
            task("old2", "להחזיר ספר", "books", .day(today - 2), done: today - 2),
            task("old3", "לגזום את השיחים", "garden", .day(today - 2), done: today - 2),
        ]
        if !allDone {
            data.tasks.append(task("tent", "לבדוק את האוהל", "trip", .unplanned))
            var roof = task("roof", "לקבל הצעת מחיר לתיקון הגג", "home", .unplanned)
            roof.waiting = Waiting(from: "הקבלן", since: today - 9)
            var boiler = task("boiler", "לקבל אישור להחלפת הדוד", "home", .day(today - 3))
            boiler.waiting = Waiting(from: "ועד הבית", since: today - 3)
            var order = task("order", "לברר מתי מגיע הספר שהזמנתי", "books", .unplanned)
            order.waiting = Waiting(from: "חנות הספרים", since: today - 2, checkOn: today + 3)
            var cooler = task("cooler", "לקבוע מועד לתיקון המזגן", "home", .unplanned)
            cooler.waiting = Waiting(from: "הטכנאי", since: today - 5, checkOn: today)
            data.tasks += [roof, boiler, order, cooler]
        }
        if screen == "choose" {
            data.widgetMode = .chosen
            for id in ["table", "readme", "gift"] { data.setInWidget(id, true) }
        }
        // Little to do, so that what waits has rows.
        if screen == "waitwidgets" { data.tasks.removeAll { ["readme", "plants", "map", "seeds", "tent", "cooler"].contains($0.id) } }
        if ["yesterday", "missed"].contains(screen) {
            var stretch = task("stretch", "מתיחות בבוקר", nil, .day(today - 3))
            (stretch.repeats, stretch.importance, stretch.log) = (.daily, 3, [today - 2])
            data.tasks.append(stretch)
        }
        if screen == "settings" { data.regularTime = ClockTime(hour: 9, minute: 0) }
        for (id, importance) in ["table": 4, "plants": 2, "readme": 5, "novel": 1, "map": 3, "boxes": 2, "seeds": 4, "tent": 4, "roof": 4, "boiler": 3, "order": 2, "cooler": 3] {
            if let index = data.tasks.firstIndex(where: { $0.id == id }) { data.tasks[index].importance = importance }
        }
        data.tasks[0].note = "לשאול על מקום ליד החלון."
        data.tasks[0].steps = [Step(title: "לברר שעות פתיחה", isDone: true), Step(title: "להתקשר")]
        return data
    }
}
#endif
