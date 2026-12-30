import SwiftUI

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
