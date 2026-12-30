import SwiftUI

/// One card above the tasks: a tip at the first use, or a reminder to back up.
struct WeekCard: View {
    @Environment(AppModel.self) private var model
    @AppStorage("tip") private var tip = 0
    @AppStorage("lastBackup") private var lastBackup = ""
    @AppStorage("backupSnoozed") private var snoozed = ""
    @State private var problem: String?

    private static let tips = [
        "החלקה של משימה שמאלה מסמנת שהיא בוצעה. החלקה ימינה מעבירה אותה למחר.",
        "לחיצה על יום מציגה רק אותו. החצים עוברים לשבוע אחר.",
        "אפשר לכתוב הכול במשפט אחד: \"לקנות חלב מחר ב-10:00 חשיבות 4\".",
    ]

    var body: some View {
        if model.data.tasks.isEmpty || model.problem != nil {
            EmptyView()
        } else if Self.tips.indices.contains(tip) {
            card("טיפ \(tip + 1) מתוך \(Self.tips.count)", Self.tips[tip]) {
                Button(tip + 1 == Self.tips.count ? "הבנתי" : "הטיפ הבא") { withAnimation(.snappy) { tip += 1 } }
                Button("למדריך") {
                    tip = Self.tips.count
                    model.sheet = .guide
                }
                .foregroundStyle(Color.secondText)
            }
        } else if model.todoist.waitingCount > 0 {
            card(model.todoist.waitingCount == 1 ? "שינוי אחד מ-Todoist מחכה לאישור" : "\(model.todoist.waitingCount) שינויים מ-Todoist מחכים לאישור",
                 "הם לא ייכנסו לאפליקציה בלי אישור שלך.") {
                Button("לבדיקה") { model.sheet = .changes }
            }
        } else if model.todoist.unseen > 0 {
            card(model.todoist.unseen == 1 ? "שינוי אחד הגיע מ-Todoist" : "\(model.todoist.unseen) שינויים הגיעו מ-Todoist",
                 "אפשר לראות מה השתנה, ולבטל.") {
                Button("מה השתנה") { model.sheet = .changes }
                Button("הבנתי") { withAnimation(.snappy) { model.todoist.markSeen() } }
                    .foregroundStyle(Color.secondText)
            }
        } else if BackupReminder.isDue(last: lastBackup, snoozed: snoozed, today: model.today) {
            card(Day(iso: lastBackup) == nil ? "עוד לא נשמר גיבוי" : "עבר שבוע מהגיבוי האחרון",
                 problem ?? "המשימות נשמרות רק בטלפון.") {
                SaveBackupButton(title: "שמירת גיבוי") { problem = $0 }
                Button("לא היום") { withAnimation(.snappy) { snoozed = model.today.iso } }
                    .foregroundStyle(Color.secondText)
            }
        }
    }

    private func card<Buttons: View>(_ title: String, _ text: String, @ViewBuilder buttons: () -> Buttons) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Color.mainText)
            Text(text).font(.subheadline).foregroundStyle(Color.mainText)
            HStack(spacing: 24) { buttons().frame(minWidth: 44, minHeight: 44) }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accent)
                .buttonStyle(.borderless)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 4)
        .background(Color.card, in: .rect(cornerRadius: 22))
        .plainRow()
    }
}

/// The whole app on one page.
struct GuideScreen: View {
    /// Inside the settings there is a back button already.
    var isPushed = false
    @Environment(\.dismiss) private var dismiss

    private static let parts = [
        ("plus", "הוספה", "לוחצים על + וכותבים משפט: \"לקנות חלב מחר ב-10:00 חשיבות 4\"."),
        ("checkmark", "בוצע", "לוחצים על העיגול, או מחליקים שמאלה."),
        ("arrow.uturn.forward", "למחר", "מחליקים ימינה."),
        ("number", "חשיבות", "מ-1 עד 5. היא עולה לבד כשהמועד מתקרב. 4 ו-5 מופיעות ב\"השבוע\" גם בלי תאריך."),
        ("calendar", "ימים ושבועות", "לחיצה על יום מציגה רק אותו. החצים עוברים שבוע."),
        ("bell", "תזכורת", "קובעים יום ושעה. לחיצה ארוכה על ההתראה: \"בוצע\", \"עוד שעה\" או \"מחר\"."),
        ("hourglass", "מחכה לתשובה", "לחיצה ארוכה על משימה שתלויה במישהו אחר. היא יוצאת מהרשימה, ותזכורת יומית מזכירה מה עוד מחכה."),
        ("square.grid.2x2", "ווידג'ט", "לחיצה ארוכה על מסך הבית, \"עריכה\", \"הוספת ווידג'ט\", \"המשימות\"."),
        ("paperplane", "סוכן", "בתוך משימה, או בשלוש הנקודות של רשימה: \"הודעה לסוכן\". מדביקים ב-Claude, ואת מה שהוא מחזיר מדביקים בחלון של +."),
        ("externaldrive", "גיבוי", "בהגדרות מפעילים \"גיבוי אוטומטי\" ובוחרים תיקייה. המשימות נשמרות רק בטלפון."),
    ]

    var body: some View {
        List(Self.parts, id: \.1) { symbol, title, text in
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accent)
                    .frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body.weight(.bold)).foregroundStyle(Color.mainText)
                    Text(text).font(.subheadline).foregroundStyle(Color.secondText)
                }
            }
            .accessibilityElement(children: .combine)
        }
        .navigationTitle("איך משתמשים")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if !isPushed { Button("סיום") { dismiss() } } }
    }
}
