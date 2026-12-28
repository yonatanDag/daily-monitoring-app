import SwiftUI

/// Shows all open tasks as a text, to copy or to send to another app.
struct ExportScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        let text = TasksText.text(model.data, today: model.today)
        List {
            Section {
                Button {
                    UIPasteboard.general.string = text
                    copied = true
                } label: {
                    Label(copied ? "הועתק" : "העתקה", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .sensoryFeedback(.success, trigger: copied) { _, new in new }
                ShareLink(item: text) { Label("שיתוף", systemImage: "square.and.arrow.up") }
            } footer: {
                Text("כל המשימות הפתוחות, עם הפירוט של כל אחת. אפשר להדביק בצ'אט.")
            }
            Section {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(Color.mainText)
                    .textSelection(.enabled)
                    .padding(.vertical, 6)
            }
        }
        .tint(Color.accent)
        .onChange(of: text) { copied = false }
        .navigationTitle("ייצוא כל המשימות")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("סגירה") { dismiss() } }
        }
    }
}
