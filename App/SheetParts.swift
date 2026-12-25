import SwiftUI

/// Cancel and a main action on top, content below.
struct SheetFrame<Content: View>: View {
    let action: String
    var isEnabled = true
    let onAction: () -> Void
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let problem = model.problem {
                    Text(problem).font(.footnote).foregroundStyle(Color.delete)
                }
                content
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Button("ביטול") { dismiss() }
                    .font(.body)
                    .foregroundStyle(Color.accent)
                    .frame(minWidth: 44, minHeight: 44)
                Spacer()
                Button(action: onAction) {
                    Text(action)
                        .font(.body.weight(.bold))
                        .foregroundStyle(Color.onAccent)
                        .padding(.horizontal, 22)
                        .frame(minHeight: 44)
                        .background(Color.accent, in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(!isEnabled)
                .opacity(isEnabled ? 1 : 0.4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 12)
        }
        .presentationBackground(Color.sheet)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
    }
}

/// White rows with lines between them.
struct SheetCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    row.frame(maxWidth: .infinity, minHeight: 54)
                    if row.id != rows.last?.id { Color.line.frame(height: 1) }
                }
            }
        }
        .background(Color.sheetCard, in: .rect(cornerRadius: 22))
    }
}

/// A name on one side and a blue value on the other.
struct ValueRow: View {
    let name: String
    let value: String

    var body: some View {
        HStack {
            Text(name).foregroundStyle(Color.mainText)
            Spacer()
            Text(value).foregroundStyle(Color.accent).multilineTextAlignment(.trailing)
        }
        .font(.body.weight(.medium))
        .padding(.horizontal, 18)
        .frame(minHeight: 54)
        .contentShape(.rect)
    }
}

/// Today, tomorrow, this week, or a date. A tap on the chosen one clears it.
struct ScheduleChips: View {
    let schedule: Schedule
    var time: ClockTime?
    let today: Day
    let onSelect: (Schedule) -> Void
    var onCalendar: (Bool) -> Void = { _ in }
    @State private var showsCalendar = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip("היום", .day(today))
                    chip("מחר", .day(today + 1))
                    chip("השבוע", .week(today.weekStart))
                    Chip(text: other ?? "תאריך", isSelected: other != nil) {
                        withAnimation(.snappy) { showsCalendar.toggle() }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            if showsCalendar {
                DatePicker("תאריך", selection: date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .padding(.horizontal, 12)
                    .background(Color.sheetCard, in: .rect(cornerRadius: 22))
            }
        }
        .onChange(of: showsCalendar) { onCalendar(showsCalendar) }
    }

    private func chip(_ name: String, _ value: Schedule) -> some View {
        let isSelected = schedule == value
        return Chip(text: isSelected ? withTime(name) : name, isSelected: isSelected) {
            withAnimation(.snappy) { showsCalendar = false }
            onSelect(isSelected ? .unplanned : value)
        }
    }

    /// The text of the last chip, when no other chip fits.
    private var other: String? {
        switch schedule {
        case .unplanned: nil
        case .day(let day) where day == today || day == today + 1: nil
        case .day(let day): withTime("\(HebrewText.weekday(day)), \(day.parts.day).\(day.parts.month)")
        case .week(let start): start == today.weekStart ? nil : HebrewText.weekName(start, today: today)
        }
    }

    private func withTime(_ name: String) -> String {
        time.map { "\(name), \($0.text)" } ?? name
    }

    private var date: Binding<Date> {
        Binding {
            (schedule.day ?? today).date()
        } set: { date in
            onSelect(.day(Day(date)))
        }
    }
}

/// Five numbers to choose from. Every task needs one.
struct ImportancePicker: View {
    @Binding var importance: Int?
    /// The importance now, when a near day raised it.
    var raised: Int?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                name
                Spacer(minLength: 8)
                numbers
            }
            VStack(alignment: .leading, spacing: 0) {
                name
                numbers
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 18)
        .padding(.trailing, 12)
        .padding(.vertical, 5)
        .sensoryFeedback(.selection, trigger: importance)
    }

    private var name: some View {
        HStack(spacing: 6) {
            Text("חשיבות").font(.body.weight(.medium)).foregroundStyle(Color.mainText)
            if importance == nil {
                Text("חובה").font(.footnote.weight(.semibold)).foregroundStyle(Color.delete)
            } else if let raised, raised != importance {
                Text("עכשיו \(raised)").font(.footnote.weight(.semibold)).foregroundStyle(Color.secondText)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private var numbers: some View {
        HStack(spacing: 0) {
            ForEach(Importance.all, id: \.self) { value in
                let isSelected = importance == value
                Button { importance = value } label: {
                    Text("\(value)")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.onAccent : Color.mainText)
                        .frame(width: 36, height: 36)
                        .background(isSelected ? Color.accent : Color.control, in: .circle)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("חשיבות \(value)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

/// The list of a task, as a menu.
struct ListMenu: View {
    @Binding var listID: String?
    @Environment(AppModel.self) private var model

    var body: some View {
        Menu {
            Picker("רשימה", selection: $listID) {
                Text("כללי").tag(String?.none)
                ForEach(model.data.lists) { Text($0.name).tag(Optional($0.id)) }
            }
        } label: {
            ValueRow(name: "רשימה", value: model.listName(listID))
        }
        .buttonStyle(.plain)
    }
}
