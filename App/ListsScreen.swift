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
            ActionRow(title: "רשימה חדשה") { editor = .new }
        }
        if model.data.tasks.contains(where: { !$0.isDone }) {
            Section {
                ActionRow(title: "ייצוא כל המשימות", symbol: "square.and.arrow.up") { model.sheet = .export }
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
            EmptyMessage(text: "לא נמצאו משימות.")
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
