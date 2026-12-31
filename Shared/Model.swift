import Foundation

/// When a task should be done: on a day, some time in a week, or not planned.
/// Saved as "2026-12-24", "w2026-12-20" (the week's Sunday) or "".
enum Schedule: Hashable, Sendable {
    case unplanned
    case day(Day)
    case week(Day)

    var key: String {
        switch self {
        case .unplanned: ""
        case .day(let day): day.iso
        case .week(let start): "w" + start.iso
        }
    }

    init?(key: String) {
        if key.isEmpty {
            self = .unplanned
        } else if key.hasPrefix("w") {
            guard let day = Day(iso: String(key.dropFirst())) else { return nil }
            self = .week(day.weekStart)
        } else {
            guard let day = Day(iso: key) else { return nil }
            self = .day(day)
        }
    }

    var day: Day? {
        if case .day(let day) = self { day } else { nil }
    }
}

extension Schedule: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let schedule = Schedule(key: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a schedule")
        }
        self = schedule
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(key)
    }
}

enum RepeatRule: String, Codable, CaseIterable, Sendable {
    case daily, weekly

    var days: Int { self == .daily ? 1 : 7 }
}

struct Step: Codable, Hashable, Identifiable, Sendable {
    var id = UUID().uuidString
    var title: String
    var isDone = false
}

struct TaskItem: Codable, Hashable, Identifiable, Sendable {
    var id = UUID().uuidString
    var title: String
    var note = ""
    /// nil is the general list, "כללי".
    var listID: String?
    var schedule = Schedule.unplanned
    /// Only together with a day.
    var time: ClockTime?
    /// Only together with a day.
    var repeats: RepeatRule?
    var steps: [Step] = []
    var isDone = false
    var doneOn: Day?
    /// The days on which a repeating task was done.
    var log: [Day] = []
    var createdAt = Date.now
    /// The place among the tasks chosen for the widget, or nil. Kept on this phone only.
    /// Optional, so files saved before milestone 2 can still be read.
    var widgetOrder: Int?
    /// Where the rule of a repeating task counts from, when one date of it was moved.
    var repeatsFrom: Day?
    /// 1 to 5, as the person chose it. nil means that nothing was chosen.
    var importance: Int?
    /// The place in the one order that the person made by hand. A single list shows its own part of it.
    var listOrder: Int?
    /// Set while the task depends on an answer of someone else. Optional, so older files can still be read.
    var waiting: Waiting?
    /// The days of a repeating task that passed without a tick. Optional, so older files can still be read.
    var missed: [Day]?
    /// The steps that were ticked when its date passed. A tick for that date opens them again.
    var earlierSteps: [String]?
}

enum WidgetMode: String, Codable, Sendable {
    case automatic, chosen
}

/// The look that the person chose. Without a choice it follows the iPhone.
enum AppLook: String, Codable, Sendable {
    case light, dark
}

/// The look of the Home Screen widgets, apart from the app. Without a choice it follows the iPhone, and is `night` when that is dark.
enum WidgetLook: String, Codable, Sendable {
    case light, night, black
}

struct TaskList: Codable, Hashable, Identifiable, Sendable {
    /// The name of the list of tasks that have no list. It is not saved.
    static let general = "כללי"

    var id = UUID().uuidString
    var name: String
    /// A place in the palette of seven list colors.
    var color: Int
}

struct AppData: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version = AppData.currentVersion
    var tasks: [TaskItem] = []
    var lists: [TaskList] = []
    /// nil means automatic.
    var widgetMode: WidgetMode?
    /// nil means on.
    var remindersOff: Bool?
    /// When a task with a day and no time notifies. nil means that it does not.
    var regularTime: ClockTime?
    /// nil means as the iPhone.
    var look: AppLook?
    var widgetLook: WidgetLook?
    /// nil means that the daily reminder about what waits is on.
    var waitingReminderOff: Bool?
    /// nil means 10:00.
    var waitingTime: ClockTime?
    /// After how many days a task waits long. nil means 7.
    var waitingDays: Int?

    func task(_ id: String) -> TaskItem? {
        tasks.first { $0.id == id }
    }

    func list(_ id: String?) -> TaskList? {
        lists.first { $0.id == id }
    }

    /// A task whose list is missing belongs to the general list.
    func listName(_ id: String?) -> String { list(id)?.name ?? TaskList.general }
}
