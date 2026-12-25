import SwiftUI

struct ListsScreen: View {
    @Environment(AppModel.self) private var model
    @State private var editor: ListEditor.Target?
    @State private var showsSettings = false

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.listPath) {
            List {
                PlainSection {
                    HStack(alignment: .top) {
                        ScreenTitle(title: "רשימות", subtitle: subtitle)
                        Button { showsSettings = true } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(Color.mainText)
                                .frame(width: 48, height: 48)
                                .background(Color.control, in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("הגדרות")
                    }
                    .plainRow(top: 12, bottom: 6)
                }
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
            .taskList()
            .contentMargins(.top, 0, for: .scrollContent)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String?.self) { ListScreen(id: $0) }
        }
        .sheet(item: $editor) { ListEditor(target: $0) }
        .sheet(isPresented: $showsSettings) { SettingsScreen() }
        #if DEBUG
        .onAppear { if Demo.showsSettings { showsSettings = true } }
        #endif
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

    var body: some View {
        let open = model.open(inList: id)
        let done = model.done(inList: id)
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
            if let list = model.data.list(id) {
                Menu("אפשרויות", systemImage: "ellipsis") {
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
