import SwiftUI

/// Connects to Todoist, and shows how the copy is doing.
struct TodoistScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var disconnects = false

    private var todoist: TodoistSync { model.todoist }

    var body: some View {
        List {
            if todoist.isOn { connected } else { connecting }
        }
        .tint(Color.accent)
        .navigationTitle("סנכרון עם Todoist")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("סגירה") { dismiss() } }
        }
    }

    @ViewBuilder private var connecting: some View {
        Section {
            Link("פתיחת הדף של המפתח", destination: URL(string: "https://app.todoist.com/app/settings/integrations/developer")!)
            SecureField("מפתח", text: $key)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            PasteButton(payloadType: String.self) { texts in
                Task { @MainActor in key = texts.first ?? "" }
            }
            Button("חיבור") {
                todoist.connect(key)
                key = ""
            }
            .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            problem
        } header: { SectionTitle(text: "חיבור") } footer: {
            Text("ב-Todoist, תחת Settings, ‏Integrations, ‏Developer, לוחצים על Copy API token ומדביקים כאן. המפתח פותח את כל החשבון ב-Todoist, ולכן לא שולחים אותו לאף אחד. הוא נשמר רק בטלפון הזה, ולא נכנס לגיבוי.")
        }
        about
    }

    @ViewBuilder private var connected: some View {
        Section {
            LabeledContent("ב-Todoist", value: "\(todoist.copy.openCount(model.data)) מתוך \(model.data.tasks.count { !$0.isDone })")
            if let last = todoist.copy.lastCopy {
                LabeledContent("עדכון אחרון", value: last.formatted(date: .abbreviated, time: .shortened))
            }
            Button(todoist.isWorking ? "מסנכרן..." : "סנכרון עכשיו") { todoist.start(reads: true) }
                .disabled(todoist.isWorking)
            problem
        } header: { SectionTitle(text: "משימות פתוחות") }
        Section {
            NavigationLink { OutsideChangesScreen() } label: {
                LabeledContent("מה השתנה מבחוץ", value: todoist.waitingCount == 0 ? "" : "\(todoist.waitingCount) לאישור")
            }
            if FileManager.default.fileExists(atPath: TodoistSync.backupFile.path) {
                ShareLink("הגיבוי שלפני הקריאה הראשונה", item: TodoistSync.backupFile)
            }
        }
        about
        Section {
            Button("ניתוק", role: .destructive) { disconnects = true }
                .confirmationDialog("לנתק את Todoist?", isPresented: $disconnects, titleVisibility: .visible) {
                    Button("ניתוק", role: .destructive) { todoist.disconnect() }
                } message: {
                    Text("המפתח יימחק מהטלפון. המשימות בטלפון והעותק ב-Todoist יישארו.")
                }
        }
    }

    private var about: some View {
        Section {
            Text("המשימות הפתוחות נמצאות גם בפרויקט \"\(TodoistCopy.projectName)\" ב-Todoist, כדי שסוכן יוכל לעבוד איתן. שינוי שלו מגיע לכאן כשפותחים את האפליקציה, ולפעמים גם ברקע. לפני מחיקה האפליקציה שואלת. אם אותו פרט השתנה בשני המקומות, הטלפון קובע. צעדים עוברים רק מהטלפון ל-Todoist.")
                .font(.footnote)
                .foregroundStyle(Color.secondText)
        }
    }

    @ViewBuilder private var problem: some View {
        if let text = todoist.problem {
            Text(text).font(.footnote).foregroundStyle(Color.delete)
        }
    }
}
