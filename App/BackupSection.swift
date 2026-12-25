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

/// The part of the settings that saves all tasks to a file and brings them back.
struct BackupSection: View {
    let onDone: () -> Void
    @Environment(AppModel.self) private var model
    @AppStorage("lastBackup") private var lastBackup = ""
    @State private var file: BackupFile?
    @State private var saves = false
    @State private var opens = false
    @State private var restores = false
    @State private var backup: AppData?
    @State private var problem: String?

    var body: some View {
        Section {
            Button("שמירת גיבוי") {
                do {
                    file = BackupFile(content: try TaskStore.encode(model.data))
                    saves = true
                } catch {
                    problem = "הגיבוי לא נשמר. \(error.localizedDescription)"
                }
            }
            // Without this, an unreadable file would be saved as an empty backup.
            .disabled(model.problem != nil)
            .fileExporter(isPresented: $saves, document: file, contentType: .json, defaultFilename: "Tasks \(model.today.iso)") { result in
                switch result {
                case .success: (lastBackup, problem) = (model.today.iso, nil)
                case .failure(let error): problem = "הגיבוי לא נשמר. \(error.localizedDescription)"
                }
            }
            Button("שחזור מגיבוי") { opens = true }
                .fileImporter(isPresented: $opens, allowedContentTypes: [.json], onCompletion: read)
                .confirmationDialog("להחליף את כל המשימות?", isPresented: $restores, titleVisibility: .visible, presenting: backup) { backup in
                    Button("החלפה", role: .destructive) {
                        if model.replaceAll(with: backup) { onDone() }
                    }
                } message: { backup in
                    Text("בגיבוי יש \(backup.tasks.count) משימות ו-\(backup.lists.count) רשימות. הן יבואו במקום מה שיש עכשיו באפליקציה.")
                }
            if let problem { Text(problem).font(.footnote).foregroundStyle(Color.delete) }
        } header: { SectionTitle(text: "גיבוי") } footer: {
            Text("\(last) המשימות נשמרות רק בטלפון, ומחיקת האפליקציה מוחקת גם אותן. כדאי לשמור את הקובץ ב-iCloud Drive.")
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
