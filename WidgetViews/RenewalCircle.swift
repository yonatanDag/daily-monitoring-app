import SwiftUI
import WidgetKit

/// How many days the app still opens before it has to be renewed. A tap opens the renewal in the settings.
struct RenewalCircle: View {
    /// Nil when it is not known.
    let end: Day?
    let today: Day

    var body: some View {
        ZStack {
            LockScreenRing(share: end.map { Renewal.part(end: $0, today: today) } ?? 0)
            label.lineLimit(1)
        }
        .widgetURL(Renewal.show)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("חידוש האפליקציה: \(end.map { Renewal.text(end: $0, today: today) } ?? "לא ידוע")")
    }

    @ViewBuilder private var label: some View {
        switch end.map({ $0.number - today.number }) {
        case nil:
            Text("?").font(.title2.weight(.bold))
        case let left? where left < 0:
            Image(systemName: "exclamationmark").font(.title2.weight(.bold))
        case 0?:
            Text("היום").font(.system(size: 17, weight: .bold))
        case let left?:
            VStack(spacing: -3) {
                Text("\(left)").font(.system(size: 24, weight: .bold)).minimumScaleFactor(0.6)
                // Tells it apart from the circle of the tasks.
                Text(left == 1 ? "יום" : "ימים").font(.system(size: 12, weight: .semibold))
            }
        }
    }
}
