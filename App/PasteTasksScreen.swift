import SwiftUI

/// Turns a copied text into tasks, and shows them before they are added.
struct PasteTasksScreen: View {
    /// Inside the settings there is a back button already.
    var isPushed = true
    /// Leaves for a place where the new tasks can be seen.
    let onDone: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var listID: String?
    @State private var importance: Int?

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
                Text("משימה בכל שורה. שורה שמסתיימת בנקודתיים, למשל \"בית:\", היא שם הרשימה של השורות שאחריה. אפשר לכתוב גם יום ושעה: \"לקנות חלב מחר ב-10:00\", וגם חשיבות מ-1 עד 5: \"חשיבות 4\". משימה שתלויה במישהו אחר: \"לקבל אישור מחכה לתשובה מהבנק לבדוק ב-10.1\". משימה שכבר קיימת לא תתווסף שוב, אלא תתעדכן.")
            }
            Section {
                ListMenu(listID: $listID).listRowInsets(EdgeInsets())
            } footer: {
                Text("לשורות שאין מעליהן שם של רשימה.")
            }
            if needsImportance(lines) {
                Section {
                    ImportancePicker(importance: $importance).listRowInsets(EdgeInsets())
                } footer: {
                    Text("למשימות חדשות שלא כתובה בשורה שלהן חשיבות.")
                }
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
            if !isPushed {
                ToolbarItem(placement: .cancellationAction) { Button("ביטול") { dismiss() } }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("הוספה") {
                    if model.add(pasted, to: listID, importance: importance) { onDone() }
                }
                .disabled(lines.isEmpty || importance == nil && needsImportance(lines))
            }
        }
    }

    private func needsImportance(_ lines: [PastedTasks.Line]) -> Bool {
        lines.contains { $0.importance == nil && model.data.openTask(like: $0) == nil }
    }

    private func row(_ line: PastedTasks.Line) -> some View {
        let task = TaskItem(title: line.title, schedule: line.schedule, time: line.time)
        let known = model.data.openTask(like: line).map { model.data.tasks[$0] }
        let importance = line.importance ?? (known == nil ? importance : nil)
        var waiting: String?
        var check: String?
        if let found = line.waiting {
            waiting = "מחכה לתשובה"
            if let from = found.from { waiting = "מחכה לתשובה מ: \(from)" }
            if let day = found.checkOn { check = "לבדוק שוב ב-\(HebrewText.dayAndMonth(day))" }
        }
        let details: [String?] = [
            known == nil ? nil : "עדכון של משימה קיימת",
            line.list ?? model.listName(known.map(\.listID) ?? listID),
            HebrewText.when(task, today: model.today),
            importance.map { "חשיבות \($0)" },
            waiting,
            check,
        ]
        return VStack(alignment: .leading, spacing: 2) {
            Text(line.title).font(.body.weight(.medium)).foregroundStyle(Color.mainText)
            Text(details.compactMap(\.self).joined(separator: ", ")).font(.footnote).foregroundStyle(Color.secondText)
        }
        .accessibilityElement(children: .combine)
    }
}
