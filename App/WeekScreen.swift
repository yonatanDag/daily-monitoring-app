import SwiftUI

struct WeekScreen: View {
    @Environment(AppModel.self) private var model
    @AppStorage("weekByList") private var byList = false

    var body: some View {
        let plan = model.plan
        List {
            PlainSection {
                header(plan).plainRow(top: 12)
                weekRow(plan).plainRow(bottom: 6, sides: 8)
                if !byList {
                    DayStrip(plan: plan).plainRow(bottom: 14)
                    if model.selectedDay == nil, hasChips(plan) { ListChips().plainRow(bottom: 8, sides: 0) }
                }
                if model.selectedDay == nil { WeekCard() }
            }
            content(plan)
        }
        .taskList()
        .contentMargins(.top, 0, for: .scrollContent)
        .onChange(of: byList) { model.filter = .all; model.selectedDay = nil }
    }

    // MARK: Header

    private func header(_ plan: WeekPlan) -> some View {
        HStack(spacing: 10) {
            ScreenTitle(title: HebrewText.weekName(plan.start, today: model.today))
            Picker("תצוגה", selection: $byList.animation(.snappy)) {
                Image(systemName: "calendar").accessibilityLabel("לפי יום").tag(false)
                Image(systemName: "list.bullet").accessibilityLabel("לפי רשימה").tag(true)
            }
            .pickerStyle(.segmented)
            .controlSize(.large)
            .frame(width: 108)
        }
    }

    /// The dates of the week between two arrows. The next week is on the left.
    private func weekRow(_ plan: WeekPlan) -> some View {
        HStack(spacing: 4) {
            arrow("chevron.backward", "השבוע הקודם", to: plan.start - 7)
            Text(subtitle(plan))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.secondText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            arrow("chevron.forward", "השבוע הבא", to: plan.start + 7)
        }
    }

    private func arrow(_ symbol: String, _ name: String, to week: Day) -> some View {
        Button { model.showWeek(week) } label: {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accent)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }

    private func subtitle(_ plan: WeekPlan) -> String {
        let range = HebrewText.weekRange(plan.start)
        return plan.total == 0 ? range : "\(range), \(plan.done.count) מתוך \(plan.total) בוצעו"
    }

    private func hasChips(_ plan: WeekPlan) -> Bool {
        !model.data.lists.isEmpty && (model.filter != .all || !plan.open.isEmpty)
    }

    // MARK: Content

    @ViewBuilder private func content(_ plan: WeekPlan) -> some View {
        if let day = model.selectedDay, !byList {
            dayContent(day, plan)
        } else if plan.open.isEmpty, plan.fromYesterday.isEmpty {
            closedContent(plan)
            waitingContent(plan)
        } else {
            if byList { listContent(plan) } else { weekContent(plan) }
            waitingContent(plan)
            moreFromLists(plan)
            doneContent(plan)
        }
    }

    /// The way to what waits for an answer. It is not a part of the week, so it is one row.
    @ViewBuilder private func waitingContent(_ plan: WeekPlan) -> some View {
        if plan.start == model.today.weekStart, model.filter == .all, !model.waitingTasks.isEmpty {
            Section { WaitingLink() }
        }
    }

    /// The tasks without a date that the week does not show by itself.
    @ViewBuilder private func moreFromLists(_ plan: WeekPlan) -> some View {
        let shown = Set(plan.important.map(\.id))
        if plan.start >= model.today.weekStart, model.filter == .all,
           model.openTasks.contains(where: { $0.schedule == .unplanned && $0.waiting == nil && !shown.contains($0.id) }) {
            PlainSection {
                button("בחירה מהרשימות", prominent: false) { model.sheet = .plan }
            }
        }
    }

    /// What was done this week, below everything else.
    @ViewBuilder private func doneContent(_ plan: WeekPlan) -> some View {
        let done = plan.done.filter { !model.justDone.contains($0.task.id) }
        if !done.isEmpty {
            Section {
                ForEach(done) { entry in
                    TaskRow(
                        task: entry.task, trailing: entry.day == model.today ? "היום" : HebrewText.weekday(entry.day), isDone: true
                    ) { model.reopen(entry) }
                }
            } header: { SectionTitle(text: "בוצע") }
        }
    }

    @ViewBuilder private func weekContent(_ plan: WeekPlan) -> some View {
        if plan.start == model.today.weekStart {
            let later = plan.days.filter { $0.day > model.today + 1 }.flatMap(\.open) + plan.loose
            group("היום", plan.days.first { $0.day == model.today }?.open ?? [], missed: plan.fromYesterday, on: model.today - 1) { $0.time?.text }
            group("חשוב, בלי תאריך", plan.important) { _ in nil }
            group("מחר", plan.days.first { $0.day == model.today + 1 }?.open ?? []) { $0.time?.text }
            group("בהמשך השבוע", later) { HebrewText.when($0, today: model.today) }
        } else {
            ForEach(plan.days) { day in
                group("\(HebrewText.weekday(day.day)), \(HebrewText.dayAndMonth(day.day))", day.open) { $0.time?.text }
            }
            group("במהלך השבוע", plan.loose) { _ in nil }
        }
    }

    @ViewBuilder private func dayContent(_ day: Day, _ plan: WeekPlan) -> some View {
        let open = plan.days.first { $0.day == day }?.open ?? []
        let missed = day == model.today ? plan.fromYesterday : plan.days.first { $0.day == day }?.missed ?? []
        let done = plan.done.filter { $0.day == day && !model.justDone.contains($0.task.id) }
        let relative = HebrewText.name(day, today: model.today)
        let title = day == model.today || day == model.today + 1 ? relative : HebrewText.weekday(day)
        group("\(title), \(HebrewText.dayAndMonth(day))", open, missed: missed, on: day == model.today ? day - 1 : day) { $0.time?.text }
        if !done.isEmpty {
            Section {
                ForEach(done) { entry in
                    TaskRow(task: entry.task, isDone: true) { model.reopen(entry) }
                }
            } header: { SectionTitle(text: "בוצע") }
        }
        if open.isEmpty && missed.isEmpty && done.isEmpty {
            message("אין משימות ביום הזה.")
        }
    }

    @ViewBuilder private func listContent(_ plan: WeekPlan) -> some View {
        let groups = Dictionary(grouping: plan.open, by: \.listID)
        let missed = Dictionary(grouping: plan.fromYesterday, by: \.listID)
        ForEach(model.visibleLists.filter { groups[$0] != nil || missed[$0] != nil }, id: \.self) { id in
            let tasks = groups[id] ?? []
            Section {
                HStack {
                    Text(model.listName(id))
                    Spacer()
                    Text("\(tasks.count { !$0.isDone })")
                }
                .font(.callout.weight(.bold))
                .foregroundStyle(model.data.color(ofList: id))
                .padding(.top, 12)
                .listRowInsets(EdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18))
                .listRowBackground(Color.card)
                .listRowSeparator(.hidden)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                ForEach(tasks) { task in
                    TaskRow(task: task, trailing: HebrewText.when(task, today: model.today), minHeight: 48)
                        .listRowSeparator(.hidden)
                }
                missedRows(missed[id] ?? [], on: model.today - 1, minHeight: 48).listRowSeparator(.hidden)
            }
        }
    }

    @ViewBuilder private func closedContent(_ plan: WeekPlan) -> some View {
        if model.filter != .all {
            message("אין משימות פתוחות ברשימה הזאת השבוע.")
            doneContent(plan)
        } else if plan.start < model.today.weekStart {
            if plan.done.isEmpty {
                message("לא נרשמו משימות בשבוע הזה.")
            } else {
                doneContent(plan)
            }
            PlainSection {
                button("חזרה להשבוע", prominent: false) { model.showWeek(model.today.weekStart) }
            }
        } else if plan.total == 0 {
            PlainSection {
                BigState(symbol: "plus", ring: .ringTrack, mark: .secondText,
                         title: "\(HebrewText.weekName(plan.start, today: model.today)) עוד ריק",
                         text: "הוסף משימה חדשה, או בחר מה לקדם מהרשימות שלך.")
                    .plainRow()
                if model.data.tasks.contains(where: { !$0.isDone && $0.schedule == .unplanned && $0.waiting == nil }) {
                    button("בחירה מהרשימות", prominent: true) { model.sheet = .plan }
                }
            }
        } else {
            PlainSection {
                BigState(symbol: "checkmark", ring: .accent, mark: .accent, title: "הכול בוצע",
                         text: plan.done.count == 1 ? "משימה אחת בוצעה." : "\(plan.done.count) משימות בוצעו השבוע.")
                    .plainRow()
                button("לתכנן את השבוע הבא", prominent: false) { model.showWeek(plan.start + 7) }
            }
            doneContent(plan)
        }
    }

    private func message(_ text: String) -> some View {
        PlainSection {
            Text(text)
                .foregroundStyle(Color.secondText)
                .frame(maxWidth: .infinity)
                .plainRow(top: 40)
        }
    }

    private func button(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.bold))
                .foregroundStyle(prominent ? Color.onAccent : Color.mainText)
                .padding(.horizontal, 30)
                .frame(minHeight: 54)
                .background(prominent ? Color.accent : Color.control, in: .capsule)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .plainRow(top: 26)
    }

    /// - Parameter missed: repeating tasks that were not ticked on the passed day `day`.
    @ViewBuilder private func group(
        _ title: String, _ tasks: [TaskItem], missed: [TaskItem] = [], on day: Day? = nil, trailing: @escaping (TaskItem) -> String?
    ) -> some View {
        if !tasks.isEmpty || !missed.isEmpty {
            Section {
                ForEach(tasks) { TaskRow(task: $0, trailing: trailing($0)) }
                if let day { missedRows(missed, on: day) }
            } header: { SectionTitle(text: title) }
        }
    }

    /// Only a tick is possible here, and it counts for that day.
    private func missedRows(_ tasks: [TaskItem], on day: Day, minHeight: Double = 54) -> some View {
        // Another id than the row of today has.
        ForEach(tasks, id: \.missedRowID) { task in
            TaskRow(task: task, trailing: day == model.today - 1 ? "מאתמול" : nil, minHeight: minHeight, isMissed: true) {
                model.finish(task, missed: day)
            }
        }
    }
}

private extension TaskItem {
    var missedRowID: String { id + "|missed" }
}

/// Seven days with a ring each, Sunday first. Swipe to see another week.
private struct DayStrip: View {
    let plan: WeekPlan
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            ForEach(plan.days) { day in
                button(day).frame(maxWidth: .infinity)
            }
        }
        .contentShape(.rect)
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { drag in
            guard abs(drag.translation.width) > abs(drag.translation.height) * 2 else { return }
            // The next week is on the left, so the finger pulls it in to the right.
            model.showWeek(model.week + (drag.translation.width > 0 ? 7 : -7))
        })
        .accessibilityAction(named: "השבוע הבא") { model.showWeek(model.week + 7) }
        .accessibilityAction(named: "השבוע הקודם") { model.showWeek(model.week - 7) }
    }

    private func button(_ day: WeekPlan.DayPlan) -> some View {
        let isToday = day.day == model.today
        let isSelected = day.day == model.selectedDay
        return Button {
            withAnimation(.snappy) { model.selectedDay = isSelected ? nil : day.day }
        } label: {
            VStack(spacing: 6) {
                Text(HebrewText.weekdayLetters[day.day.weekday])
                    .font(.footnote.weight(isToday ? .bold : .medium))
                    .foregroundStyle(isToday ? Color.accent : Color.secondText)
                ZStack {
                    if isToday {
                        Circle().fill(Color.accent).padding(6)
                    } else if isSelected {
                        Circle().fill(Color.control).padding(6)
                    }
                    Circle().inset(by: 1.75).stroke(Color.ringTrack, lineWidth: 3.5)
                    Circle().inset(by: 1.75).trim(from: 0, to: day.share)
                        .stroke(Color.accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        // Right to left turns the rotation around, and then the ring would start at the bottom.
                        .environment(\.layoutDirection, .leftToRight)
                    Text("\(day.day.parts.day)")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isToday ? Color.onAccent : Color.mainText)
                }
                .frame(width: 44, height: 44)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(HebrewText.weekday(day.day)), \(HebrewText.dayAndMonth(day.day))")
        .accessibilityValue("\(day.doneCount) מתוך \(day.total) בוצעו")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Filters the week by list.
private struct ListChips: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip("הכול", .all, color: nil)
                ForEach(model.visibleLists, id: \.self) { id in
                    chip(model.listName(id), .only(id), color: model.data.color(ofList: id))
                }
            }
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, 20, for: .scrollContent)
    }

    private func chip(_ name: String, _ filter: AppModel.ListFilter, color: Color?) -> some View {
        let isSelected = model.filter == filter
        return Button {
            withAnimation(.snappy) { model.filter = isSelected ? .all : filter }
        } label: {
            HStack(spacing: 8) {
                if let color { Circle().fill(color).frame(width: 10, height: 10) }
                Text(name).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(isSelected ? Color.screen : Color.mainText)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(isSelected ? Color.mainText : Color.card, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
