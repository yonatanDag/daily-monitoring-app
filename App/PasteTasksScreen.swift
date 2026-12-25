import SwiftUI

/// Turns a copied text into tasks, and shows them before they are added.
struct PasteTasksScreen: View {
    /// Closes the settings too, so the new tasks can be seen.
    let onDone: () -> Void
    @Environment(AppModel.self) private var model
    @State private var text = ""
    @State private var listID: String?

    private var pasted: PastedTasks { PastedTasks(text, today: model.today, now: model.now) }

    var body: some View {
        let lines = pasted.lines
        List {
            Section {
                TextEditor(text: $text)
                    .font(.body)
                    .frame(minHeight: 150)
                    .accessibilityLabel("רשימת המשימות")
                PasteButton(payloadType: String.self) { texts in
                    let new = texts.joined(separator: "\n")
                    Task { @MainActor in text = text.isEmpty ? new : text + "\n" + new }
                }
            } footer: {
                Text("משימה בכל שורה. שורה שמסתיימת בנקודתיים, למשל \"בית:\", היא שם הרשימה של השורות שאחריה. אפשר לכתוב גם יום ושעה: \"לקנות חלב מחר ב-10:00\".")
            }
            Section {
                ListMenu(listID: $listID).listRowInsets(EdgeInsets())
            } footer: {
                Text("לשורות שאין מעליהן שם של רשימה.")
            }
            if !lines.isEmpty {
                Section {
                    ForEach(lines.indices, id: \.self) { row(lines[$0]) }
                } header: { SectionTitle(text: lines.count == 1 ? "משימה אחת" : "\(lines.count) משימות") }
            }
        }
        .navigationTitle("הוספת כמה משימות")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("הוספה") {
                if model.add(pasted, to: listID) { onDone() }
            }
            .disabled(lines.isEmpty)
        }
    }

    private func row(_ line: PastedTasks.Line) -> some View {
        let task = TaskItem(title: line.title, schedule: line.schedule, time: line.time)
        let details = [line.list ?? model.listName(listID), HebrewText.when(task, today: model.today)]
        return VStack(alignment: .leading, spacing: 2) {
            Text(line.title).font(.body.weight(.medium)).foregroundStyle(Color.mainText)
            Text(details.compactMap(\.self).joined(separator: ", ")).font(.footnote).foregroundStyle(Color.secondText)
        }
        .accessibilityElement(children: .combine)
    }
}
