import SwiftUI
import WidgetKit

struct TaskScreen: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = TaskStore.current()
    @State private var task = TaskItem.sample
    @State private var problem: String?
    @State private var taps = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("השבוע")
                    .font(.largeTitle.weight(.heavy))
                    .foregroundStyle(Color.mainText)
                    .accessibilityAddTraits(.isHeader)
                row
                diagnostics
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Color.screen)
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .onChange(of: scenePhase, initial: true) { _, phase in
            // The widget may have changed the task while the app was away.
            if phase == .active { reload() }
        }
    }

    private var row: some View {
        Button(action: toggle) {
            HStack(spacing: 12) {
                DoneCircle(isDone: task.isDone, size: 26)
                Text(task.title)
                    .font(.body.weight(.medium))
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? Color.secondText : Color.mainText)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 54)
            .background(Color.card, in: .rect(cornerRadius: 22))
            .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(task.title)
        .accessibilityValue(task.isDone ? "בוצע" : "לא בוצע")
        .accessibilityHint(task.isDone ? "ביטול הסימון" : "סימון כבוצע")
    }

    /// Only for milestone 0. Remove it once sharing is proven.
    private var diagnostics: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("גרסה \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")")
            if let group = store.group {
                Text("App Group: התקבל")
                Text(verbatim: group.identifier)
                Text(verbatim: group.container.lastPathComponent)
            } else {
                Text("App Group: לא התקבל. האפליקציה והווידג'ט לא חולקים מידע.")
            }
            if let date = task.changedAt, let writer = task.changedBy {
                Text("שינוי אחרון: \(writer == .widget ? "מהווידג'ט" : "מהאפליקציה"), \(date.formatted(date: .omitted, time: .standard))")
            }
            if let problem {
                Text("שגיאה: \(problem)")
            }
        }
        .font(.footnote)
        .foregroundStyle(Color.secondText)
        .textSelection(.enabled)
    }

    private func reload() {
        attempt { try store.load() }
    }

    private func toggle() {
        taps += 1
        attempt { try store.setDone(!task.isDone, by: .app) }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.tasks)
    }

    private func attempt(_ work: () throws -> TaskItem) {
        do {
            let updated = try work()
            withAnimation(.snappy) { task = updated }
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }
}
