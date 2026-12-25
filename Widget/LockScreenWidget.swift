import ActivityKit
import SwiftUI
import WidgetKit

struct LockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LockScreenAttributes.self) { context in
            LockScreenRows(rows: context.state.rows)
                .activityBackgroundTint(Color.black.opacity(0.65))
                .activitySystemActionForegroundColor(Color.white)
        } dynamicIsland: { context in
            // The target phone has no Dynamic Island, but iOS asks for these.
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    LockScreenRows(rows: Array(context.state.rows.prefix(2)))
                }
            } compactLeading: {
                Image(systemName: "checklist")
            } compactTrailing: {
                Text("\(context.state.left)")
            } minimal: {
                Text("\(context.state.left)")
            }
        }
    }
}
