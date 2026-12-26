import SwiftUI
import WidgetKit

/// A small circle for the Lock Screen. It reads only the last day, never the tasks.
struct RenewalWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.renewal, provider: RenewalProvider()) { entry in
            RenewalCircle(end: entry.end, today: Day(entry.date))
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "he_IL"))
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("ימים עד החידוש")
        .description("כמה ימים נשארו עד שצריך לחדש את האפליקציה")
        .supportedFamilies([.accessoryCircular])
    }
}

struct RenewalEntry: TimelineEntry {
    let date: Date
    let end: Day?
}

struct RenewalProvider: TimelineProvider {
    func placeholder(in context: Context) -> RenewalEntry {
        RenewalEntry(date: .now, end: Day(.now) + 5)
    }

    func getSnapshot(in context: Context, completion: @escaping (RenewalEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : RenewalEntry(date: .now, end: Renewal.sharedEnd()))
    }

    /// Now, and at each midnight until the end.
    func getTimeline(in context: Context, completion: @escaping (Timeline<RenewalEntry>) -> Void) {
        let calendar = Calendar.gregorianHere
        let now = Date.now
        let end = Renewal.sharedEnd()
        let entries = Renewal.countdown(end: end, today: Day(now)).enumerated().map { index, day in
            RenewalEntry(date: index == 0 ? now : calendar.startOfDay(for: day.date()), end: end)
        }
        // Asked again every day, in case the end has changed.
        let tomorrow = calendar.startOfDay(for: (Day(now) + 1).date())
        completion(Timeline(entries: entries, policy: .after(tomorrow)))
    }
}
