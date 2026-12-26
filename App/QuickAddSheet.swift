import SwiftUI
import UIKit

/// One line of text becomes a task. The understood part turns blue, and its chip shows the result.
struct QuickAddSheet: View {
    @State private var text: String
    @State private var listID: String?
    /// Set once a chip was tapped. From then on the text no longer decides.
    @State private var chosen: (schedule: Schedule, time: ClockTime?)?
    /// Set once a number was tapped. From then on the text no longer decides.
    @State private var choseImportance = false
    @State private var chosenImportance: Int?
    @State private var showsCalendar = false
    @ScaledMetric(relativeTo: .body) private var height = 417.0
    private let fallback: Schedule
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    init(model: AppModel) {
        fallback = model.newTaskSchedule
        _listID = State(initialValue: model.newTaskList)
        #if DEBUG
        _text = State(initialValue: Demo.quickText)
        #else
        _text = State(initialValue: "")
        #endif
    }

    private var parsed: QuickText { QuickText(text, today: model.today, now: model.now) }
    private var title: String { chosen == nil ? parsed.title : QuickText.clean(text) }
    private var schedule: Schedule { chosen?.schedule ?? parsed.schedule ?? fallback }
    private var time: ClockTime? {
        guard schedule.day != nil else { return nil }
        return chosen == nil ? parsed.time : chosen?.time
    }

    private var importance: Binding<Int?> {
        Binding { choseImportance ? chosenImportance : chosen == nil ? parsed.importance : nil } set: {
            (chosenImportance, choseImportance) = ($0, true)
        }
    }

    var body: some View {
        SheetFrame(action: "הוספה", isEnabled: !title.isEmpty && importance.wrappedValue != nil, onAction: add) {
            QuickTextField(text: $text, found: chosen == nil ? parsed.found : [], onSubmit: add)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("מה צריך לעשות?")
                            .font(.title3.weight(.medium))
                            .foregroundStyle(Color.secondText)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .padding(18)
                .background(Color.sheetCard, in: .rect(cornerRadius: 22))
            ScheduleChips(schedule: schedule, time: time, today: model.today, onSelect: select) { showsCalendar = $0 }
            SheetCard {
                ImportancePicker(importance: importance)
                ListMenu(listID: $listID)
            }
            if text.isEmpty {
                Button("הדבקה של כמה משימות יחד") { model.sheet = .paste }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accent)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        // As high as its content, right above the keyboard. The calendar needs the whole screen.
        .presentationDetents(showsCalendar ? [.large] : [.height(height), .large])
    }

    private func select(_ new: Schedule) {
        let found = parsed
        if chosen == nil, found.schedule != nil || found.importance != nil, new != .unplanned {
            // Another day was meant, so the words about the day are not part of the name.
            importance.wrappedValue = importance.wrappedValue
            chosen = (new, found.time)
            text = found.title
        } else {
            // Clearing a wrong guess keeps the words in the name.
            chosen = (new, chosen?.time)
        }
    }

    private func add() {
        guard !title.isEmpty, importance.wrappedValue != nil else { return }
        let task = TaskItem(title: title, listID: listID, schedule: schedule, time: time, importance: importance.wrappedValue)
        if model.add(task) { dismiss() }
    }
}

/// A text view, because a SwiftUI text field cannot color a part of its text while typing.
private struct QuickTextField: UIViewRepresentable {
    @Binding var text: String
    let found: [NSRange]
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.isScrollEnabled = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.returnKeyType = .done
        view.accessibilityLabel = "משימה חדשה"
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // The view must be on the screen before the keyboard can open.
        Task { @MainActor in view.becomeFirstResponder() }
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        if view.text != text { view.text = text }
        color(view)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let height = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: height)
    }

    /// Changes only colors, so the cursor stays where it is.
    private func color(_ view: UITextView) {
        let body = UIFont.preferredFont(forTextStyle: .title3)
        let font = UIFont.systemFont(ofSize: body.pointSize, weight: .medium)
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = .rightToLeft
        style.alignment = .right
        let plain: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: UIColor(Color.mainText), .paragraphStyle: style,
        ]
        let storage = view.textStorage
        storage.beginEditing()
        storage.setAttributes(plain, range: NSRange(location: 0, length: storage.length))
        for range in found where NSMaxRange(range) <= storage.length {
            storage.addAttribute(.foregroundColor, value: UIColor(Color.accent), range: range)
        }
        storage.endEditing()
        view.typingAttributes = plain
        view.tintColor = UIColor(Color.accent)
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: QuickTextField

        init(_ parent: QuickTextField) {
            self.parent = parent
        }

        func textViewDidChange(_ view: UITextView) {
            parent.text = view.text
        }

        func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard text == "\n" else { return true }
            parent.onSubmit()
            return false
        }
    }
}
