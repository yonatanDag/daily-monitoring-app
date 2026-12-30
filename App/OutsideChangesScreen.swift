import SwiftUI

/// "מה השתנה מבחוץ": what others changed in Todoist, first what waits for a decision.
struct OutsideChangesScreen: View {
    /// Inside the screen of Todoist there is a back button already.
    var isPushed = true
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private var todoist: TodoistSync { model.todoist }

    var body: some View {
        let pending = todoist.copy.pending ?? []
        List {
            if pending.isEmpty, todoist.changes.isEmpty {
                Text("עוד לא הגיעו שינויים מ-Todoist.").foregroundStyle(Color.secondText)
            }
            ForEach(pending) { one in
                Section { decision(one) } header: {
                    if one.id == pending.first?.id { SectionTitle(text: "מחכים לאישור") }
                } footer: {
                    if one.id == pending.last?.id {
                        Text("\"לא\" משאיר את הטלפון כמו שהוא, ומתקן את Todoist בהתאם: משימה חדשה שלא אושרה נמחקת שם, ומשימה שסומנה נפתחת שם מחדש.")
                    }
                }
            }
            if !todoist.changes.isEmpty {
                Section {
                    ForEach(todoist.changes) { history($0) }
                } header: { SectionTitle(text: "נכנסו לאפליקציה") } footer: {
                    Text("נשמרים 50 השינויים האחרונים. \"ביטול\" מחזיר את מה שהיה, גם ב-Todoist.")
                }
            }
        }
        .tint(Color.accent)
        .navigationTitle("מה השתנה מבחוץ")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isPushed { ToolbarItem(placement: .cancellationAction) { Button("סגירה") { dismiss() } } }
        }
        .onDisappear { todoist.markSeen() }
    }

    @ViewBuilder private func decision(_ one: TodoistCopy.Incoming) -> some View {
        let (before, after) = todoist.copy.preview(one, model.data, today: model.today)
        let change = OutsideChange(date: .now, before: before, after: after)
        details(change, note: reason(one))
        HStack(spacing: 12) {
            Button("לאשר") {
                withAnimation(.snappy) { _ = todoist.accept(one) }
                todoist.start()
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(Color.onAccent)
            .accessibilityLabel("לאשר: \(change.title)")
            Button("לא") { withAnimation(.snappy) { todoist.refuse(one) } }
                .buttonStyle(.bordered)
                .accessibilityLabel("לא לאשר: \(change.title)")
        }
        .controlSize(.large)
    }

    private func reason(_ one: TodoistCopy.Incoming) -> String? {
        var parts: [String] = []
        if one.state == .done, let date = one.completedAt {
            parts.append("סומנה ב-Todoist ב-\(HebrewText.dayAndMonth(Day(date))), \(ClockTime(date).text).")
        }
        switch one.reason {
        case .early: parts.append("המועד הזה עוד לא הגיע. אישור יעביר את המשימה למועד שאחריו.")
        case .twin: parts.append("כבר יש משימה פתוחה באותו שם. אישור יוסיף עוד אחת.")
        case .deleted: parts.append("נמחקה ב-Todoist או הוצאה מהפרויקט. אישור ימחק אותה גם מהטלפון.")
        case .first, .many, nil: break
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    @ViewBuilder private func history(_ one: OutsideChange) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            details(one, note: "\(HebrewText.dayAndMonth(Day(one.date))), \(ClockTime(one.date).text)")
            if one.isUndone {
                Text("בוטל").font(.footnote.weight(.semibold)).foregroundStyle(Color.secondText)
            } else if one.canUndo(model.data) {
                Button("ביטול") { withAnimation(.snappy) { todoist.undo(one) } }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accent)
                    .buttonStyle(.borderless)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .accessibilityLabel("ביטול: \(one.title)")
            }
        }
    }

    private func details(_ one: OutsideChange, note: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(one.name).font(.footnote.weight(.semibold)).foregroundStyle(one.kind == .deleted ? Color.delete : Color.accent)
            Text(one.title).font(.body.weight(.medium)).foregroundStyle(Color.mainText)
            ForEach(one.lines(model.data, today: model.today), id: \.self) { line in
                Text(line).font(.subheadline).foregroundStyle(Color.mainText)
            }
            if let note { Text(note).font(.footnote).foregroundStyle(Color.secondText) }
        }
        .accessibilityElement(children: .combine)
    }
}
