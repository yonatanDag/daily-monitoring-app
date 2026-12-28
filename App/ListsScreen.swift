import ActivityKit
import SwiftUI

struct ListsScreen: View {
    @Environment(AppModel.self) private var model
    @State private var editor: ListEditor.Target?
    @State private var search = ""
    @FocusState private var isSearching: Bool

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.listPath) {
            List {
                PlainSection {
                    ScreenTitle(title: "רשימות", subtitle: subtitle).plainRow(top: 12, bottom: 10)
                    searchField.plainRow()
                }
                if QuickText.clean(search).isEmpty { lists } else { results }
            }
            .taskList()
            // The keyboard covers the end of the results.
            .scrollDismissesKeyboard(.immediately)
            .contentMargins(.top, 0, for: .scrollContent)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AppModel.ListPage.self) { page in
                switch page {
                case .tasks(let lists): ListScreen(lists: lists)
                case .waiting: WaitingScreen()
                }
            }
        }
        .sheet(item: $editor) { ListEditor(target: $0) }
        #if DEBUG
        .onAppear { search = Demo.searchText }
        #endif
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.secondText).accessibilityHidden(true)
            TextField("חיפוש", text: $search, prompt: Text("חיפוש משימה").foregroundStyle(Color.secondText))
                .focused($isSearching)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .frame(minHeight: 48)
            if !search.isEmpty {
                Button { (search, isSearching) = ("", false) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.secondText)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("ניקוי החיפוש")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, search.isEmpty ? 16 : 4)
        .background(Color.card, in: .capsule)
    }

    @ViewBuilder private var lists: some View {
        if !model.visibleLists.isEmpty {
            Section {
                row(.all, "הכול", count: model.openTasks.count) {
                    Image(systemName: "tray.full.fill").font(.title3).foregroundStyle(Color.accent)
                }
                ForEach(model.visibleLists, id: \.self) { id in
                    row(.only(id), model.listName(id), count: model.openTasks.count { $0.listID == id }) {
                        Circle().fill(model.data.color(ofList: id))
                        Circle().fill(Color.card).frame(width: 12, height: 12)
                    }
                }
            }
        }
        if !model.waitingTasks.isEmpty {
            Section { WaitingLink() }
        }
        Section {
            Button { editor = .new } label: {
                Text("רשימה חדשה")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accent)
                    .frame(maxWidth: .infinity, minHeight: 54)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.card)
        }
        if model.data.tasks.contains(where: { !$0.isDone }) {
            Section {
                Button { model.sheet = .export } label: {
                    Label("ייצוא כל המשימות", systemImage: "square.and.arrow.up")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accent)
                        .frame(maxWidth: .infinity, minHeight: 54)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.card)
            } footer: {
                Text("טקסט עם כל הפרטים, להדבקה בצ'אט.")
            }
        }
    }

    @ViewBuilder private var results: some View {
        let found = model.search(search)
        if !found.open.isEmpty {
            Section {
                ForEach(found.open) { TaskRow(task: $0, trailing: HebrewText.when($0, today: model.today)) }
            }
        }
        if !found.done.isEmpty {
            Section {
                ForEach(found.done) { TaskRow(task: $0) }
            } header: { SectionTitle(text: "בוצע") }
        }
        if found.open.isEmpty && found.done.isEmpty {
            PlainSection {
                Text("לא נמצאו משימות.")
                    .foregroundStyle(Color.secondText)
                    .frame(maxWidth: .infinity)
                    .plainRow(top: 40)
            }
        }
    }

    private var subtitle: String {
        let count = model.openTasks.count
        return count == 1 ? "משימה פתוחה אחת" : "\(count) משימות פתוחות"
    }

    private func row<Icon: View>(
        _ lists: AppModel.ListFilter, _ name: String, count: Int, @ViewBuilder icon: () -> Icon
    ) -> some View {
        let symbol = ZStack { icon() }
        return Button { model.listPath.append(.tasks(lists)) } label: {
            HStack(spacing: 14) {
                symbol.frame(width: 34, height: 34).accessibilityHidden(true)
                Text(name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.mainText)
                    .multilineTextAlignment(.leading)
                Spacer()
                Text("\(count)")
                    .foregroundStyle(Color.secondText)
                Image(systemName: "chevron.forward")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.secondText)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 64)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowBackground(Color.card)
        .listRowSeparatorTint(Color.line)
        .alignmentGuide(.listRowSeparatorLeading) { _ in -16 }
    }
}

/// All tasks of one list, or the open tasks of all lists.
struct ListScreen: View {
    let lists: AppModel.ListFilter
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var editor: ListEditor.Target?
    @State private var asksToDelete = false
    @State private var arranges = false
    @AppStorage private var order: ListOrder

    init(lists: AppModel.ListFilter) {
        self.lists = lists
        _order = lists == .all
            ? AppStorage(wrappedValue: .byImportance, "allOrder")
            : AppStorage(wrappedValue: .byDate, Self.orderKey)
    }

    /// One choice for all the single lists.
    fileprivate static let orderKey = "listOrder"

    private var list: TaskList? {
        if case .only(let id) = lists { model.data.list(id) } else { nil }
    }

    private var done: [TaskItem] {
        if case .only(let id) = lists { model.done(inList: id) } else { [] }
    }

    private var emptyText: String {
        let waiting = model.waitingTasks.count { lists == .all || lists == .only($0.listID) }
        if waiting > 0 { return "אין משימות פתוחות. \(HebrewText.waiting(waiting))." }
        return lists == .all ? "אין משימות פתוחות." : "הרשימה ריקה."
    }

    var body: some View {
        let open = model.open(in: lists, order: order)
        let waiting = model.waitingTasks.filter { lists == .all || lists == .only($0.listID) }
        List {
            if !open.isEmpty {
                Section {
                    ForEach(open) { TaskRow(task: $0, trailing: HebrewText.when($0, today: model.today)) }
                }
            }
            if !done.isEmpty {
                Section {
                    ForEach(done) { TaskRow(task: $0) }
                } header: { SectionTitle(text: "בוצע") }
            }
            if open.isEmpty && done.isEmpty {
                PlainSection {
                    Text(emptyText)
                        .foregroundStyle(Color.secondText)
                        .frame(maxWidth: .infinity)
                        .plainRow(top: 40)
                }
            }
        }
        .taskList()
        .navigationTitle(lists == .all ? "הכול" : list?.name ?? "כללי")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if order == .mine {
                Button("שינוי הסדר", systemImage: "arrow.up.arrow.down") { arranges = true }
            }
            Menu("אפשרויות", systemImage: "ellipsis") {
                Picker("סדר", selection: $order.animation(.snappy)) {
                    Text("לפי תאריך").tag(ListOrder.byDate)
                    Text("לפי חשיבות").tag(ListOrder.byImportance)
                    Text("הסדר שלי").tag(ListOrder.mine)
                }
                Button("הודעה לסוכן", systemImage: "paperplane") {
                    UIPasteboard.general.string = AgentMessage.text(for: open + waiting, data: model.data, today: model.today)
                    model.toast = AppModel.Toast(text: "ההודעה הועתקה. אפשר להדביק אצל הסוכן")
                }
                .disabled(open.isEmpty && waiting.isEmpty)
                if let list {
                    Button("שינוי שם וצבע", systemImage: "pencil") { editor = .existing(list) }
                    Button("מחיקת הרשימה", systemImage: "trash", role: .destructive) { asksToDelete = true }
                }
            }
        }
        .confirmationDialog("למחוק את הרשימה?", isPresented: $asksToDelete, titleVisibility: .visible) {
            Button("מחיקה", role: .destructive) {
                if let list, model.update({ $0.deleteList(list.id) }) { dismiss() }
            }
        } message: {
            Text("המשימות שבה יעברו לרשימה כללי.")
        }
        .sheet(item: $editor) { ListEditor(target: $0) }
        .sheet(isPresented: $arranges) { ArrangeSheet(tasks: open, isAll: lists == .all) }
        // Choosing it is a wish to sort, so the handles come at once.
        .onChange(of: order) { if order == .mine { arranges = true } }
        #if DEBUG
        .onAppear { if Demo.arranges { arranges = true } }
        #endif
    }
}

/// Sorts a list by hand. The rows are light and have handles, so a drag starts at once, and everything is saved together.
private struct ArrangeSheet: View {
    @State var tasks: [TaskItem]
    let isAll: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(tasks) { task in
                        HStack(spacing: 10) {
                            Text(task.title).font(.body.weight(.medium)).lineLimit(2)
                            Spacer(minLength: 0)
                            ImportanceBadge(task, today: model.today)
                        }
                        .frame(minHeight: 40)
                    }
                    .onMove { tasks.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text(isAll ? "גוררים מהידית שבקצה השורה. הסדר מתעדכן גם בכל רשימה." : "גוררים מהידית שבקצה השורה.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("הסדר שלי")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("ביטול") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("שמירה") {
                        guard model.update({ $0.arrange(tasks.map(\.id)) }) else { return }
                        // An order made for all lists shows in each of them too.
                        if isAll { UserDefaults.standard.set(ListOrder.mine.rawValue, forKey: ListScreen.orderKey) }
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.large])
    }
}

struct ListEditor: View {
    enum Target: Identifiable {
        case new
        case existing(TaskList)

        var id: String {
            switch self {
            case .new: ""
            case .existing(let list): list.id
            }
        }
    }

    let target: Target
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = 0
    @FocusState private var isFocused: Bool

    var body: some View {
        SheetFrame(action: "שמירה", isEnabled: !cleanName.isEmpty, onAction: save) {
            TextField("שם הרשימה", text: $name)
                .font(.title3.weight(.semibold))
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit { if !cleanName.isEmpty { save() } }
                .padding(18)
                .background(Color.sheetCard, in: .rect(cornerRadius: 22))
            HStack(spacing: 0) {
                ForEach(0..<ListColor.count, id: \.self) { index in
                    Button { color = index } label: {
                        ZStack {
                            Circle().fill(ListColor.color(index)).frame(width: 34, height: 34)
                            if color == index {
                                Circle().strokeBorder(Color.mainText, lineWidth: 2.5).frame(width: 44, height: 44)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ListColor.names[index])
                    .accessibilityAddTraits(color == index ? .isSelected : [])
                }
            }
        }
        .presentationDetents([.medium])
        .onAppear {
            switch target {
            case .new: color = model.data.nextColor
            case .existing(let list): (name, color) = (list.name, list.color)
            }
            isFocused = true
        }
    }

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() {
        let saved = model.update { data in
            switch target {
            case .new:
                data.lists.append(TaskList(name: cleanName, color: color))
            case .existing(let list):
                guard let index = data.lists.firstIndex(where: { $0.id == list.id }) else { return }
                data.lists[index].name = cleanName
                data.lists[index].color = color
            }
        }
        if saved { dismiss() }
    }
}

struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var showsLockScreen = LockScreen.isOn
    @State private var morning = LockScreen.morning

    var body: some View {
        NavigationStack {
            List {
                NavigationLink("איך משתמשים") { GuideScreen(isPushed: true) }
                if let end = model.renewalEnd {
                    Section {
                        LabeledContent("תוקף", value: Renewal.text(end: end, today: model.today))
                        Button("חידוש עכשיו") { if let url = Renewal.run { openURL(url) } }
                        Button("כבר חידשתי") { Task { await model.renewed() } }
                    } header: { SectionTitle(text: "חידוש האפליקציה") } footer: {
                        Text("בבית, כשהמחשב דלוק והטלפון באותו Wi-Fi. \"חידוש עכשיו\" מפעיל את קיצור הדרך \"\(Renewal.shortcut)\". בשלושת הימים האחרונים תגיע תזכורת ב-\(Renewal.time.text).")
                    }
                }
                Section {
                    Picker("האפליקציה", selection: look) {
                        Text("אוטומטי").tag(AppLook?.none)
                        Text("בהיר").tag(Optional(AppLook.light))
                        Text("כהה").tag(Optional(AppLook.dark))
                    }
                    Picker("הווידג'טים", selection: widgetLook) {
                        Text("אוטומטי").tag(WidgetLook?.none)
                        Text("בהיר").tag(Optional(WidgetLook.light))
                        Text("כחול לילה").tag(Optional(WidgetLook.night))
                        Text("שחור").tag(Optional(WidgetLook.black))
                    }
                } header: { SectionTitle(text: "מראה") } footer: {
                    Text("אוטומטי הוא לפי האייפון.")
                }
                Section {
                    Toggle("משימות במסך הנעילה", isOn: $showsLockScreen)
                        .tint(Color.accent)
                        .onChange(of: showsLockScreen) {
                            LockScreen.isOn = showsLockScreen
                            model.syncLockScreen()
                        }
                    if showsLockScreen {
                        Toggle("להציג לבד כל בוקר", isOn: hasMorning).tint(Color.accent)
                        if morning != nil {
                            DatePicker("שעת ההצגה", selection: morningDate, displayedComponents: .hourAndMinute)
                        }
                    }
                    if showsLockScreen, !ActivityAuthorizationInfo().areActivitiesEnabled {
                        Button("הפעילויות החיות חסומות. פתיחת הגדרות האייפון") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                } header: { SectionTitle(text: "מסך הנעילה") } footer: {
                    Text("ארבע המשימות החשובות, לכל רוחב המסך. אחרי כ-8 שעות האייפון עוצר אותן, ופתיחת האפליקציה מחזירה אותן. ההצגה בבוקר מגיעה עם צליל, ונקבעת מחדש בכל פתיחה של האפליקציה.")
                }
                Section {
                    NavigationLink {
                        WidgetTasksScreen(isPushed: true)
                    } label: {
                        LabeledContent("מה יופיע בווידג'ט", value: model.data.widgetMode == .chosen ? "מה שבחרתי" : "אוטומטי")
                    }
                } header: { SectionTitle(text: "ווידג'ט") }
                Section {
                    Toggle("התראות", isOn: reminders)
                    if reminders.wrappedValue {
                        Toggle("תזכורת גם למשימות בלי שעה", isOn: hasRegularTime)
                        if model.data.regularTime != nil {
                            DatePicker("שעה רגילה", selection: regularTime, displayedComponents: .hourAndMinute)
                        }
                        if model.remindersBlocked {
                            Button("ההתראות חסומות. פתיחת הגדרות האייפון") {
                                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                            }
                        }
                    }
                } header: { SectionTitle(text: "תזכורות") } footer: {
                    Text("משימה עם שעה מקבלת התראה בשעה שלה.")
                }
                .tint(Color.accent)
                WaitingSettings()
                Section {
                    NavigationLink("הוספת כמה משימות") { PasteTasksScreen { model.tab = .lists } }
                } header: { SectionTitle(text: "משימות") } footer: {
                    Text("הדבקה של רשימה מוכנה, משימה בכל שורה.")
                }
                Section {
                    Button { model.sheet = .todoist } label: {
                        LabeledContent("העתקה ל-Todoist", value: !model.todoist.isOn ? "כבוי" : model.todoist.problem == nil ? "פועל" : "יש בעיה")
                    }
                } footer: {
                    Text("כדי שסוכן יוכל לקרוא את המשימות.")
                }
                BackupSection { model.select(.week) }
                LabeledContent("גרסה", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
            }
            .navigationTitle("הגדרות")
        }
    }

    private var look: Binding<AppLook?> {
        Binding { model.data.look } set: { new in model.update { $0.look = new } }
    }

    private var widgetLook: Binding<WidgetLook?> {
        Binding { model.data.widgetLook } set: { new in model.update { $0.widgetLook = new } }
    }

    private var hasMorning: Binding<Bool> {
        Binding { morning != nil } set: { setMorning($0 ? ClockTime(hour: 7, minute: 0) : nil) }
    }

    private var morningDate: Binding<Date> {
        Binding { morning?.date ?? .now } set: { setMorning(ClockTime($0)) }
    }

    private func setMorning(_ time: ClockTime?) {
        morning = time
        LockScreen.morning = time
        model.syncLockScreen()
    }

    private var reminders: Binding<Bool> {
        Binding { model.data.remindersOff != true } set: { isOn in
            model.update { $0.remindersOff = isOn ? nil : true }
        }
    }

    private var hasRegularTime: Binding<Bool> {
        Binding { model.data.regularTime != nil } set: { isOn in
            model.update { $0.regularTime = isOn ? ClockTime(hour: 9, minute: 0) : nil }
        }
    }

    private var regularTime: Binding<Date> {
        Binding { model.data.regularTime?.date ?? .now } set: { date in
            model.update { $0.regularTime = ClockTime(date) }
        }
    }
}
