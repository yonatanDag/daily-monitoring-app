import SwiftUI
import UniformTypeIdentifiers

struct BackupFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    let content: Data

    init(content: Data) {
        self.content = content
    }

    init(configuration: ReadConfiguration) throws {
        content = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: content)
    }
}

/// Saves all tasks to a file, and remembers the day.
struct SaveBackupButton: View {
    let title: String
    /// nil after a backup that worked.
    let onProblem: (String?) -> Void
    @Environment(AppModel.self) private var model
    @AppStorage("lastBackup") private var lastBackup = ""
    @State private var file: BackupFile?
    @State private var saves = false

    var body: some View {
        Button(title) {
            do {
                file = BackupFile(content: try TaskStore.encode(model.data))
                saves = true
            } catch {
                onProblem("הגיבוי לא נשמר. \(error.localizedDescription)")
            }
        }
        // Without this, an unreadable file would be saved as an empty backup.
        .disabled(model.problem != nil)
        .fileExporter(isPresented: $saves, document: file, contentType: .json, defaultFilename: "Tasks \(model.today.iso)") { result in
            switch result {
            case .success:
                onProblem(nil)
                lastBackup = model.today.iso
            case .failure(let error): onProblem("הגיבוי לא נשמר. \(error.localizedDescription)")
            }
        }
    }
}

/// The part of the settings that saves all tasks to a file and brings them back.
struct BackupSection: View {
    let onDone: () -> Void
    @Environment(AppModel.self) private var model
    @AppStorage("lastBackup") private var lastBackup = ""
    @State private var opens = false
    @State private var picksFolder = false
    @State private var isAutomatic = AutoBackup.isOn
    @State private var restores = false
    @State private var backup: AppData?
    @State private var problem: String?

    var body: some View {
        Section {
            Toggle("גיבוי אוטומטי", isOn: automatic)
                .tint(Color.accent)
                .fileImporter(isPresented: $picksFolder, allowedContentTypes: [.folder], onCompletion: useFolder)
            if isAutomatic {
                LabeledContent("תיקייה", value: AutoBackup.folderName ?? "לא נמצאה")
            }
            SaveBackupButton(title: "שמירת גיבוי") { problem = $0 }
            Button("שחזור מגיבוי") { opens = true }
                .fileImporter(isPresented: $opens, allowedContentTypes: [.json], onCompletion: read)
                .confirmationDialog("להחליף את כל המשימות?", isPresented: $restores, titleVisibility: .visible, presenting: backup) { backup in
                    Button("החלפה", role: .destructive) {
                        if model.replaceAll(with: backup) { onDone() }
                    }
                } message: { backup in
                    Text("בגיבוי יש \(backup.tasks.count) משימות ו-\(backup.lists.count) רשימות. הן יבואו במקום מה שיש עכשיו באפליקציה.")
                }
            if let problem = problem ?? model.backupProblem.map({ "הגיבוי האוטומטי לא נשמר. \($0)" }) {
                Text(problem).font(.footnote).foregroundStyle(Color.delete)
            }
        } header: { SectionTitle(text: "גיבוי") } footer: {
            Text("\(last) המשימות נשמרות רק בטלפון, ומחיקת האפליקציה מוחקת גם אותן. גיבוי אוטומטי נשמר לבד בכל יום שבו משתמשים באפליקציה, בתיקייה שבוחרים פעם אחת, ונשארים שלושת האחרונים. כדאי לבחור תיקייה ב-iCloud Drive.")
        }
    }

    /// Turning it on asks for the folder first.
    private var automatic: Binding<Bool> {
        Binding { isAutomatic } set: { isOn in
            if isOn {
                picksFolder = true
            } else {
                AutoBackup.turnOff()
                isAutomatic = false
            }
        }
    }

    private func useFolder(_ result: Result<URL, Error>) {
        do {
            try AutoBackup.choose(result.get())
            (isAutomatic, problem) = (true, nil)
            model.backUp(isNewFolder: true)
        } catch {
            problem = "לא ניתן להשתמש בתיקייה הזאת. \(error.localizedDescription)"
        }
    }

    private var last: String {
        guard let day = Day(iso: lastBackup) else { return "עוד לא נשמר גיבוי." }
        return "הגיבוי האחרון: \(HebrewText.dayAndMonth(day))."
    }

    private func read(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let isOpen = url.startAccessingSecurityScopedResource()
            defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
            backup = try TaskStore.decode(Data(contentsOf: url))
            problem = nil
            restores = true
        } catch {
            problem = "לא ניתן לקרוא את הקובץ הזה."
        }
    }
}
