import SwiftUI

/// Everything that depends on an answer of someone else.
struct WaitingScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tasks = model.waitingTasks
        List {
            if tasks.isEmpty {
                PlainSection {
                    Text("שום דבר לא מחכה לתשובה.")
                        .foregroundStyle(Color.secondText)
                        .frame(maxWidth: .infinity)
                        .plainRow(top: 40)
                }
            } else {
                Section {
                    ForEach(tasks) { TaskRow(task: $0) }
                } footer: {
                    Text("המשימות האלה לא נספרות במה שנשאר לך. לחיצה ארוכה: \"ענו לי\", \"עוד לא ענו\" או \"פניתי שוב\".")
                }
                Section {
                    Button { model.copyCheck(model.unanswered) } label: {
                        Text("הודעה לבדיקה על כולן")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.accent)
                            .frame(maxWidth: .infinity, minHeight: 54)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.card)
                } footer: {
                    Text("מעתיק הודעה לסוכן, שיבדוק אם כבר ענו ויכין תזכורת למי שלא.")
                }
            }
        }
        .taskList()
        .navigationTitle("מחכה לתשובה")
        .navigationBarTitleDisplayMode(.large)
    }
}

/// The row that opens it, in "השבוע" and in "רשימות".
struct WaitingLink: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tasks = model.waitingTasks
        let long = tasks.count { model.data.isLong($0, today: model.today) }
        Button { model.showWaiting() } label: {
            HStack(spacing: 14) {
                Image(systemName: "hourglass")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.waiting)
                    .frame(width: 34, height: 34)
                    .background(Color.waiting.opacity(0.14), in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("מחכה לתשובה").font(.body.weight(.semibold)).foregroundStyle(Color.mainText)
                    if long > 0 {
                        Text(long == 1 ? "אחת מחכה הרבה זמן" : "\(long) מחכות הרבה זמן")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.waiting)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer()
                Text("\(tasks.count)").foregroundStyle(Color.secondText)
                Image(systemName: "chevron.forward")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.secondText)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 64)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowBackground(Color.card)
    }
}

/// Under the name of a task that waits: who has to answer, and when to check.
struct WaitingDetails: View {
    let waiting: Waiting
    let today: Day

    var body: some View {
        if waiting.isDue(on: today) {
            Text(waiting.from.map { "לבדוק אם ענו: \($0)" } ?? "לבדוק אם ענו")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.waiting)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Color.waiting.opacity(0.14), in: .rect(cornerRadius: 8))
        } else {
            VStack(alignment: .leading, spacing: 1) {
                if let from = waiting.from { Text("מחכה ל: \(from)") }
                if let day = waiting.checkOn { Text("לבדוק שוב: יום \(HebrewText.weekday(day)), \(HebrewText.dayAndMonth(day))") }
            }
            .font(.footnote)
            .foregroundStyle(Color.secondText)
        }
    }
}

/// Tomorrow, in three days, in a week, or any later day.
struct CheckDayPicker: View {
    @Binding var day: Day?
    let today: Day
    @State private var showsCalendar = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Two lines, so that no choice is cut off.
            HStack(spacing: 8) {
                chip("מחר", 1)
                chip("בעוד 3 ימים", 3)
            }
            HStack(spacing: 8) {
                chip("בעוד שבוע", 7)
                Chip(text: other ?? "תאריך", isSelected: other != nil, fill: Color.control) {
                    withAnimation(.snappy) {
                        showsCalendar.toggle()
                        if showsCalendar, day == nil { day = today + 1 }
                    }
                }
            }
            if showsCalendar {
                DatePicker("תאריך", selection: date, in: (today + 1).date()..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
            }
        }
    }

    private func chip(_ name: String, _ days: Int) -> some View {
        Chip(text: name, isSelected: day == today + days, fill: Color.control) {
            withAnimation(.snappy) { (day, showsCalendar) = (today + days, false) }
        }
    }

    /// The text of the last chip, when no other chip fits.
    private var other: String? {
        guard let day, ![1, 3, 7].contains(day.number - today.number) else { return nil }
        return "\(day.parts.day).\(day.parts.month)"
    }

    private var date: Binding<Date> {
        Binding { (day ?? today + 1).date() } set: { day = Day($0) }
    }
}

/// "עוד לא ענו": when to check again.
struct CheckDaySheet: View {
    let task: TaskItem
    @State private var day: Day?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetFrame(action: "שמירה", isEnabled: day != nil, onAction: save) {
            Text("מתי לבדוק שוב?")
                .font(.title2.weight(.heavy))
                .foregroundStyle(Color.mainText)
                .accessibilityAddTraits(.isHeader)
            Text(task.title).foregroundStyle(Color.secondText)
            CheckDayPicker(day: $day, today: model.today)
                .padding(14)
                .background(Color.sheetCard, in: .rect(cornerRadius: 22))
            Text("עד אז המשימה נשארת ב\"מחכה לתשובה\". ביום עצמו היא חוזרת להיום, ומגיעה התראה.")
                .font(.footnote)
                .foregroundStyle(Color.secondText)
                .padding(.horizontal, 18)
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        if let day, model.checkAgain(task, on: day) { dismiss() }
    }
}

struct WaitingSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            if model.data.remindersOff != true {
                Toggle("תזכורת יומית", isOn: isOn)
                // Also without the daily one, because the day to check notifies at this time.
                DatePicker("שעה", selection: time, displayedComponents: .hourAndMinute)
            }
            Picker("\"מחכה הרבה זמן\" אחרי", selection: days) {
                ForEach(1...30, id: \.self) { Text(Waiting.daysText($0)).tag($0) }
            }
        } header: { SectionTitle(text: "מחכה לתשובה") } footer: {
            Text("תזכורת אחת ביום, עם כל מה שמחכה. אם שום דבר לא מחכה, היא לא נשלחת. בתאריך בדיקה מגיעה התראה באותה שעה, גם בלי התזכורת היומית.")
        }
        .tint(Color.accent)
    }

    private var isOn: Binding<Bool> {
        Binding { model.data.waitingReminderOff != true } set: { isOn in
            model.update { $0.waitingReminderOff = isOn ? nil : true }
        }
    }

    private var time: Binding<Date> {
        Binding { (model.data.waitingTime ?? Waiting.regularTime).date } set: { date in
            model.update { $0.waitingTime = ClockTime(date) }
        }
    }

    private var days: Binding<Int> {
        Binding { model.data.waitingLimit } set: { days in
            model.update { $0.waitingDays = days }
        }
    }
}
