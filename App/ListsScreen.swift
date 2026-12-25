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
                    HStack(alignment: .top) {
                        ScreenTitle(title: "רשימות", subtitle: subtitle)
                        SettingsButton()
                    }
                    .plainRow(top: 12, bottom: 10)
                    searchField.plainRow()
                }
                if QuickText.clean(search).isEmpty { lists } else { results }
            }
            .taskList()
            // The keyboard covers the end of the results.
            .scrollDismissesKeyboard(.immediately)
            .contentMargins(.top, 0, for: .scrollContent)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String?.self) { ListScreen(id: $0) }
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
                ForEach(model.visibleLists, id: \.self) { row($0) }
            }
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

    private func row(_ id: String?) -> some View {
        Button { model.listPath.append(id) } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(model.data.color(ofList: id))
                    Circle().fill(Color.card).frame(width: 12, height: 12)
                }
                .frame(width: 34, height: 34)
                Text(model.listName(id))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.mainText)
                    .multilineTextAlignment(.leading)
                Spacer()
                Text("\(model.openTasks.count { $0.listID == id })")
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

/// All tasks of one list.
struct ListScreen: View {
    /// nil is the general list.
    let id: String?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var editor: ListEditor.Target?
    @State private var asksToDelete = false
    @AppStorage("listOrder") private var order = ListOrder.byDate

    var body: some View {
        let open = model.open(inList: id, order: order)
        let done = model.done(inList: id)
        List {
            if !open.isEmpty {
                Section {
                    ForEach(open) { TaskRow(task: $0, trailing: HebrewText.when($0, today: model.today)) }
                        .onMove(perform: order == .mine ? { move(open, $0, $1) } : nil)
                } footer: {
                    if order == .mine, open.count > 1 { Text("כדי לשנות את הסדר, לוחצים לחיצה ארוכה על משימה וגוררים.") }
                }
            }
            if !done.isEmpty {
                Section {
                    ForEach(done) { TaskRow(task: $0) }
                } header: { SectionTitle(text: "בוצע") }
            }
            if open.isEmpty && done.isEmpty {
                PlainSection {
                    Text("הרשימה ריקה.")
                        .foregroundStyle(Color.secondText)
                        .frame(maxWidth: .infinity)
                        .plainRow(top: 40)
                }
            }
        }
        .taskList()
        .navigationTitle(model.listName(id))
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            Menu("אפשרויות", systemImage: "ellipsis") {
                Picker("סדר", selection: $order.animation(.snappy)) {
                    Text("לפי תאריך").tag(ListOrder.byDate)
                    Text("לפי חשיבות").tag(ListOrder.byImportance)
                    Text("הסדר שלי").tag(ListOrder.mine)
                }
                if let list = model.data.list(id) {
                    Button("שינוי שם וצבע", systemImage: "pencil") { editor = .existing(list) }
                    Button("מחיקת הרשימה", systemImage: "trash", role: .destructive) { asksToDelete = true }
                }
            }
        }
        .confirmationDialog("למחוק את הרשימה?", isPresented: $asksToDelete, titleVisibility: .visible) {
            Button("מחיקה", role: .destructive) {
                if let id, model.update({ $0.deleteList(id) }) { dismiss() }
            }
        } message: {
            Text("המשימות שבה יעברו לרשימה כללי.")
        }
        .sheet(item: $editor) { ListEditor(target: $0) }
    }

    private func move(_ tasks: [TaskItem], _ from: IndexSet, _ to: Int) {
        var ids = tasks.map(\.id)
        ids.move(fromOffsets: from, toOffset: to)
        model.update { $0.arrange(ids) }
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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                NavigationLink("איך משתמשים") { GuideScreen(isPushed: true) }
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
                Section {
                    NavigationLink("הוספת כמה משימות") { PasteTasksScreen { dismiss() } }
                } header: { SectionTitle(text: "משימות") } footer: {
                    Text("הדבקה של רשימה מוכנה, משימה בכל שורה.")
                }
                BackupSection { dismiss() }
                LabeledContent("גרסה", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
            }
            .navigationTitle("הגדרות")
            .toolbar { Button("סיום") { dismiss() } }
        }
        .presentationDetents([.large])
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
