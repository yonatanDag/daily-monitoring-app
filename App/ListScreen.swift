import SwiftUI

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
                EmptyMessage(text: emptyText)
            }
        }
        .taskList()
        .navigationTitle(lists == .all ? "הכול" : list?.name ?? TaskList.general)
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
                    model.copyForAgent(AgentMessage.text(for: open + waiting, data: model.data, today: model.today))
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
