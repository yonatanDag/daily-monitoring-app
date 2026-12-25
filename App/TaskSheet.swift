import SwiftUI

/// Everything about one task. Nothing is saved before "שמירה".
struct TaskSheet: View {
    let original: TaskItem
    @State private var draft: TaskItem
    @State private var newStep = ""
    @State private var showsTime = false
    @State private var copied = false
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @FocusState private var addsStep: Bool

    init(task: TaskItem) {
        original = task
        _draft = State(initialValue: task)
    }

    var body: some View {
        SheetFrame(action: "שמירה", isEnabled: !QuickText.clean(draft.title).isEmpty && draft.importance != nil, onAction: save) {
            TextField("שם המשימה", text: $draft.title, axis: .vertical)
                .font(.title.weight(.heavy))
                .foregroundStyle(Color.mainText)

            ScheduleChips(schedule: draft.schedule, today: model.today, onSelect: select)

            SheetCard {
                Button { openTime() } label: { ValueRow(name: "תזכורת", value: draft.time?.text ?? "לא נקבעה") }
                    .buttonStyle(.plain)
                if showsTime {
                    HStack {
                        DatePicker("שעה", selection: time, displayedComponents: .hourAndMinute)
                            .datePickerStyle(.wheel)
                            .labelsHidden()
                            .frame(height: 150)
                            .clipped()
                        Button("הסרה") {
                            withAnimation(.snappy) { (draft.time, showsTime) = (nil, false) }
                        }
                        .foregroundStyle(Color.delete)
                        .frame(minWidth: 44, minHeight: 44)
                    }
                    .padding(.horizontal, 18)
                }
                ImportancePicker(importance: $draft.importance, raised: draft.importance(on: model.today))
                ListMenu(listID: $draft.listID)
                Menu {
                    Picker("חזרה", selection: repeats) {
                        Text(HebrewText.repeats(nil)).tag(RepeatRule?.none)
                        ForEach(RepeatRule.allCases, id: \.self) { Text(HebrewText.repeats($0)).tag(Optional($0)) }
                    }
                } label: {
                    ValueRow(name: "חזרה", value: HebrewText.repeats(draft.repeats))
                }
                .buttonStyle(.plain)
                Toggle("להציג בווידג'ט", isOn: inWidget)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.mainText)
                    .tint(Color.accent)
                    .padding(.horizontal, 18)
            }
            if draft.time != nil, model.remindersBlocked || model.data.remindersOff == true {
                Text(model.remindersBlocked ? "ההתראות חסומות, ולכן לא תגיע תזכורת. אפשר לאשר אותן במסך ההגדרות." : "ההתראות כבויות במסך ההגדרות, ולכן לא תגיע תזכורת.")
                    .font(.footnote)
                    .foregroundStyle(Color.secondText)
                    .padding(.horizontal, 18)
            }
            if inWidget.wrappedValue, model.data.widgetMode != .chosen {
                Text("הווידג'ט מציג עכשיו משימות באופן אוטומטי. אפשר לעבור ל\"אני בוחר\" בהגדרות.")
                    .font(.footnote)
                    .foregroundStyle(Color.secondText)
                    .padding(.horizontal, 18)
            }

            Text("צעדים")
                .font(.headline)
                .foregroundStyle(Color.mainText)
                .padding(.top, 6)
                .accessibilityAddTraits(.isHeader)
            SheetCard {
                ForEach($draft.steps) { step($0) }
                TextField("הוספת צעד", text: $newStep, prompt: Text("הוספת צעד").foregroundStyle(Color.accent))
                    .font(.body.weight(.medium))
                    .focused($addsStep)
                    .submitLabel(.next)
                    .onSubmit {
                        addStep()
                        addsStep = true
                    }
                    .padding(.horizontal, 18)
            }

            TextField("הערות", text: $draft.note, prompt: Text("פרטים, קישורים, מספרים"), axis: .vertical)
                .font(.body)
                .lineLimit(2...)
                .padding(18)
                .background(Color.sheetCard, in: .rect(cornerRadius: 22))

            SheetCard {
                Button {
                    UIPasteboard.general.string = agentText
                    copied = true
                } label: {
                    ValueRow(name: "הודעה לסוכן", value: copied ? "הועתק" : "העתקה")
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.success, trigger: copied) { _, new in new }
                ShareLink(item: agentText) { ValueRow(name: "שליחה לאפליקציה אחרת", value: "שיתוף") }
                    .buttonStyle(.plain)
            }
            .onChange(of: draft) { copied = false }

            Button("מחיקת המשימה", role: .destructive) {
                dismiss()
                model.delete(original)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(Color.delete)
            .frame(maxWidth: .infinity, minHeight: 54)
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(draft != original || !newStep.isEmpty)
    }

    private func step(_ step: Binding<Step>) -> some View {
        HStack(spacing: 12) {
            Button { step.wrappedValue.isDone.toggle() } label: {
                DoneCircle(isDone: step.wrappedValue.isDone, color: .accent, size: 24)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel(step.wrappedValue.isDone ? "ביטול הסימון: \(step.wrappedValue.title)" : "סימון כבוצע: \(step.wrappedValue.title)")
            TextField("צעד", text: step.title, axis: .vertical)
                .font(.body.weight(.medium))
                .strikethrough(step.wrappedValue.isDone)
                .foregroundStyle(step.wrappedValue.isDone ? Color.secondText : Color.mainText)
            Button {
                let id = step.wrappedValue.id
                withAnimation(.snappy) { draft.steps.removeAll { $0.id == id } }
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.secondText)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("מחיקת הצעד: \(step.wrappedValue.title)")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
    }

    /// The task as it is on the screen, also before saving.
    private var agentText: String {
        AgentMessage.text(for: draft, list: model.listName(draft.listID), today: model.today)
    }

    // MARK: Editing

    private func select(_ schedule: Schedule) {
        withAnimation(.snappy) {
            draft.schedule = schedule
            // A time and a repeat need a day.
            if schedule.day == nil { (draft.time, draft.repeats, showsTime) = (nil, nil, false) }
        }
    }

    private func needDay() {
        if draft.schedule.day == nil { draft.schedule = .day(model.today) }
    }

    private func openTime() {
        withAnimation(.snappy) {
            if draft.time == nil {
                draft.time = ClockTime(hour: 9, minute: 0)
                needDay()
                showsTime = true
            } else {
                showsTime.toggle()
            }
        }
    }

    private var time: Binding<Date> {
        Binding {
            draft.time?.date ?? .now
        } set: { draft.time = ClockTime($0) }
    }

    private var repeats: Binding<RepeatRule?> {
        Binding { draft.repeats } set: { rule in
            draft.repeats = rule
            if rule != nil { needDay() }
        }
    }

    private var inWidget: Binding<Bool> {
        Binding { draft.widgetOrder != nil } set: { draft.widgetOrder = $0 ? original.widgetOrder ?? .max : nil }
    }

    private func addStep() {
        let title = QuickText.clean(newStep)
        guard !title.isEmpty else { return }
        withAnimation(.snappy) { draft.steps.append(Step(title: title)) }
        newStep = ""
    }

    /// Writes only what was changed here, so a tick in the widget meanwhile is kept.
    private func save() {
        addStep()
        draft.title = QuickText.clean(draft.title)
        draft.steps.removeAll { QuickText.clean($0.title).isEmpty }
        let (old, new) = (original, draft)
        let saved = model.update { data in
            guard let index = data.tasks.firstIndex(where: { $0.id == old.id }) else { return }
            if new.title != old.title { data.tasks[index].title = new.title }
            if new.note != old.note { data.tasks[index].note = new.note }
            if new.listID != old.listID { (data.tasks[index].listID, data.tasks[index].listOrder) = (new.listID, nil) }
            if new.schedule != old.schedule || new.repeats != old.repeats {
                // A new day or rule counts from here.
                data.tasks[index].schedule = new.schedule
                data.tasks[index].repeatsFrom = nil
            }
            if new.importance != old.importance { data.tasks[index].importance = new.importance }
            if new.time != old.time { data.tasks[index].time = new.time }
            if new.repeats != old.repeats { data.tasks[index].repeats = new.repeats }
            if new.steps != old.steps { data.tasks[index].steps = new.steps }
            if new.widgetOrder != old.widgetOrder { data.setInWidget(old.id, new.widgetOrder != nil) }
        }
        if saved { dismiss() }
    }
}
