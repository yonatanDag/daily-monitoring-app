import ActivityKit
import SwiftUI

struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var showsLockScreen = LockScreen.isOn
    @State private var morning = LockScreen.morning

    var body: some View {
        NavigationStack {
            List {
                NavigationLink("איך משתמשים") { GuideScreen(isPushed: true) }
                if let end = model.renewalEnd {
                    Section {
                        LabeledContent("תוקף", value: Renewal.text(end: end, today: model.today))
                        Button("כבר חידשתי") { Task { await model.renewed() } }
                    } header: { SectionTitle(text: "חידוש האפליקציה") } footer: {
                        Text("\(Renewal.how) לא מוחקים את האפליקציה, כי המחיקה מוחקת גם את המשימות. אחרי ההתקנה התוקף מתעדכן לבד. אם לא, לוחצים \"כבר חידשתי\". בשלושת הימים האחרונים תגיע תזכורת ב-\(Renewal.time.text).")
                    }
                }
                Section {
                    Picker("האפליקציה", selection: look) {
                        Text("אוטומטי").tag(AppLook?.none)
                        Text("בהיר").tag(Optional(AppLook.light))
                        Text("כהה").tag(Optional(AppLook.dark))
                    }
                    Picker("הווידג'טים", selection: widgetLook) {
                        Text("אוטומטי").tag(WidgetLook?.none)
                        Text("בהיר").tag(Optional(WidgetLook.light))
                        Text("כחול לילה").tag(Optional(WidgetLook.night))
                        Text("שחור").tag(Optional(WidgetLook.black))
                    }
                } header: { SectionTitle(text: "מראה") } footer: {
                    Text("אוטומטי הוא לפי האייפון.")
                }
                Section {
                    Toggle("משימות במסך הנעילה", isOn: $showsLockScreen)
                        .tint(Color.accent)
                        .onChange(of: showsLockScreen) {
                            LockScreen.isOn = showsLockScreen
                            model.syncLockScreen()
                        }
                    if showsLockScreen {
                        Toggle("להציג לבד כל בוקר", isOn: hasMorning).tint(Color.accent)
                        if morning != nil {
                            DatePicker("שעת ההצגה", selection: morningDate, displayedComponents: .hourAndMinute)
                        }
                    }
                    if showsLockScreen, !ActivityAuthorizationInfo().areActivitiesEnabled {
                        Button("הפעילויות החיות חסומות. פתיחת הגדרות האייפון") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                } header: { SectionTitle(text: "מסך הנעילה") } footer: {
                    Text("ארבע המשימות החשובות, לכל רוחב המסך. אחרי כ-8 שעות האייפון עוצר אותן, ופתיחת האפליקציה מחזירה אותן. ההצגה בבוקר מגיעה עם צליל, ונקבעת מחדש בכל פתיחה של האפליקציה.")
                }
                Section {
                    NavigationLink {
                        WidgetTasksScreen(isPushed: true)
                    } label: {
                        LabeledContent("מה יופיע בווידג'ט", value: model.data.widgetMode == .chosen ? "מה שבחרתי" : "אוטומטי")
                    }
                } header: { SectionTitle(text: "ווידג'ט") }
                Section {
                    Toggle("התראות", isOn: reminders)
                    if reminders.wrappedValue {
                        Toggle("תזכורת גם למשימות בלי שעה", isOn: hasRegularTime)
                        if model.data.regularTime != nil {
                            DatePicker("שעה רגילה", selection: regularTime, displayedComponents: .hourAndMinute)
                        }
                        if model.remindersBlocked {
                            Button("ההתראות חסומות. פתיחת הגדרות האייפון") {
                                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                            }
                        }
                    }
                } header: { SectionTitle(text: "תזכורות") } footer: {
                    Text("משימה עם שעה מקבלת התראה בשעה שלה.")
                }
                .tint(Color.accent)
                WaitingSettings()
                Section {
                    NavigationLink("הוספת כמה משימות") { PasteTasksScreen { model.tab = .lists } }
                } header: { SectionTitle(text: "משימות") } footer: {
                    Text("הדבקה של רשימה מוכנה, משימה בכל שורה.")
                }
                Section {
                    Button { model.sheet = .todoist } label: {
                        LabeledContent("סנכרון עם Todoist", value: !model.todoist.isOn ? "כבוי" : model.todoist.problem == nil ? "פועל" : "יש בעיה")
                    }
                } footer: {
                    Text("כדי שסוכן יוכל לקרוא את המשימות ולעדכן אותן.")
                }
                BackupSection { model.select(.week) }
                LabeledContent("גרסה", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
            }
            .navigationTitle("הגדרות")
        }
    }

    private var look: Binding<AppLook?> {
        Binding { model.data.look } set: { new in model.update { $0.look = new } }
    }

    private var widgetLook: Binding<WidgetLook?> {
        Binding { model.data.widgetLook } set: { new in model.update { $0.widgetLook = new } }
    }

    private var hasMorning: Binding<Bool> {
        Binding { morning != nil } set: { setMorning($0 ? ClockTime(hour: 7, minute: 0) : nil) }
    }

    private var morningDate: Binding<Date> {
        Binding { morning?.date ?? .now } set: { setMorning(ClockTime($0)) }
    }

    private func setMorning(_ time: ClockTime?) {
        morning = time
        LockScreen.morning = time
        model.syncLockScreen()
    }

    private var reminders: Binding<Bool> {
        Binding { model.data.remindersOff != true } set: { isOn in
            model.update { $0.remindersOff = isOn ? nil : true }
        }
    }

    private var hasRegularTime: Binding<Bool> {
        Binding { model.data.regularTime != nil } set: { isOn in
            model.update { $0.regularTime = isOn ? ClockTime(hour: 9, minute: 0) : nil }
        }
    }

    private var regularTime: Binding<Date> {
        Binding { model.data.regularTime?.date ?? .now } set: { date in
            model.update { $0.regularTime = ClockTime(date) }
        }
    }
}
