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
