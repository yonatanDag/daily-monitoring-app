import AppIntents
import WidgetKit

/// The settings behind "Edit Widget". Every widget on the screen keeps its own.
struct WidgetSettingsIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "המשימות שלי"
    static let description = IntentDescription("כל ווידג'ט יכול להציג משהו אחר")

    @Parameter(title: "מה להציג", default: .automatic)
    var show: ShowOption

    /// Empty means all lists.
    @Parameter(title: "רשימה")
    var list: ListEntity?

    @Parameter(title: "סדר", default: .byImportance)
    var order: OrderOption
}

enum ShowOption: String, AppEnum {
    case automatic, today, chosen

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "מה להציג"
    static let caseDisplayRepresentations: [ShowOption: DisplayRepresentation] = [
        .automatic: "אוטומטי",
        .today: "היום",
        .chosen: "מה שבחרתי",
    ]

    var value: WidgetContent.Show {
        switch self {
        case .automatic: .automatic
        case .today: .today
        case .chosen: .chosen
        }
    }
}

enum OrderOption: String, AppEnum {
    case byImportance, byDate, byList

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "סדר"
    static let caseDisplayRepresentations: [OrderOption: DisplayRepresentation] = [
        .byImportance: "לפי חשיבות",
        .byDate: "לפי תאריך",
        .byList: "לפי רשימה",
    ]

    var value: WidgetContent.Order {
        switch self {
        case .byImportance: .byImportance
        case .byDate: .byDate
        case .byList: .byList
        }
    }
}

struct ListEntity: AppEntity {
    static let allID = "all"
    static let generalID = "general"
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "רשימה"
    static let defaultQuery = ListQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    static let all = ListEntity(id: allID, name: "כל הרשימות")

    static func everything() -> [ListEntity] {
        let lists = (try? TaskStore.current().load().lists) ?? []
        return [all, ListEntity(id: generalID, name: "כללי")] + lists.map { ListEntity(id: $0.id, name: $0.name) }
    }
}

struct ListQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ListEntity] {
        ListEntity.everything().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [ListEntity] {
        ListEntity.everything()
    }

    func defaultResult() async -> ListEntity? {
        .all
    }
}

extension WidgetSettingsIntent {
    /// A list that was deleted since is ignored, so the widget does not stay empty.
    func lists(in data: AppData) -> WidgetContent.Lists {
        switch list?.id {
        case nil, ListEntity.allID: .all
        case ListEntity.generalID: .only(nil)
        case let id?: data.list(id) == nil ? .all : .only(id)
        }
    }
}
