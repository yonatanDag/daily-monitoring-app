import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        ZStack {
            Color.screen.ignoresSafeArea()
            switch model.tab {
            case .week: WeekScreen()
            case .lists: ListsScreen()
            case .settings: SettingsScreen()
            }
        }
        // A bar and not an inset, so the list fades out behind the buttons.
        .safeAreaBar(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if let toast = model.toast { ToastView(toast: toast) }
                // Three tabs and the + have no place for the largest letters.
                BottomBar().dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 4)
            .animation(.snappy, value: model.toast?.id)
        }
        .ignoresSafeArea(.keyboard)
        .safeAreaInset(edge: .top, spacing: 0) { warning }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .add: QuickAddSheet(model: model)
            case .task(let id):
                if let task = model.data.task(id) { TaskSheet(task: task) }
            case .check(let id):
                if let task = model.data.task(id) { CheckDaySheet(task: task) }
            case .plan: PlanWeekSheet()
            case .widget: WidgetTasksScreen()
            case .guide: NavigationStack { GuideScreen() }
            case .export: NavigationStack { ExportScreen() }
            case .todoist: NavigationStack { TodoistScreen() }
            case .changes: NavigationStack { OutsideChangesScreen(isPushed: false) }
            case .paste: NavigationStack { PasteTasksScreen(isPushed: false) { model.sheet = nil } }
            }
        }
        .onChange(of: model.data.look, initial: true) { applyLook() }
        .onOpenURL { model.open($0) }
        .task(id: scenePhase) {
            guard scenePhase == .active else {
                if scenePhase == .background {
                    model.backUp()
                    model.todoist.start()
                    BackgroundRefresh.plan(model)
                }
                return
            }
            applyLook()
            model.reload()
            // The widget saves a tick in its own time, sometimes just after the app was opened.
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            model.reload()
            model.backUp()
            model.todoist.start(reads: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            model.reload()
        }
    }

    /// On the window and not with `preferredColorScheme`, which leaves an open sheet in the old look.
    private func applyLook() {
        let style: UIUserInterfaceStyle = switch model.data.look {
        case nil: .unspecified
        case .light: .light
        case .dark: .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
    }

    @ViewBuilder private var warning: some View {
        if let text = model.problem ?? (model.isShared ? nil : "אין אחסון משותף עם הווידג'ט. כדאי להתקין מחדש דרך iloader, בלי למחוק את האפליקציה.") {
            Text(text)
                .font(.footnote)
                .foregroundStyle(Color.mainText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.control, in: .rect(cornerRadius: 14))
                .padding(.horizontal, 20)
        }
    }
}

private struct BottomBar: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .body) private var height = 62.0

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack {
                HStack(spacing: 0) {
                    tab("השבוע", .week)
                    tab("רשימות", .lists)
                    tab("הגדרות", .settings)
                }
                .padding(5)
                .frame(height: min(height, 80))
                .glassEffect(.regular.interactive(), in: .capsule)

                Spacer()

                Button { model.sheet = .add } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Color.onAccent)
                        .frame(width: 62, height: 62)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(Color.accent).interactive(), in: .circle)
                .accessibilityLabel("משימה חדשה")
            }
        }
    }

    private func tab(_ title: String, _ tab: AppModel.Tab) -> some View {
        let isSelected = model.tab == tab
        return Button { model.select(tab) } label: {
            Text(title)
                .font(.body.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Color.mainText : Color.secondText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 16)
                .frame(maxHeight: .infinity)
                .background { if isSelected { Capsule().fill(Color.control) } }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ToastView: View {
    let toast: AppModel.Toast
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            Text(toast.text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.mainText)
            Spacer()
            if let undo = toast.undo {
                Button("ביטול") {
                    undo()
                    model.toast = nil
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accent)
                .frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: .capsule)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .task(id: toast.id) {
            AccessibilityNotification.Announcement(toast.text).post()
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled, model.toast?.id == toast.id { model.toast = nil }
        }
    }
}
