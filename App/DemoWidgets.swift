#if DEBUG
import SwiftUI
import WidgetKit

/// The widgets at the sizes of a 428 x 926 phone, for the screenshots of the build.
struct DemoWidgets: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = WidgetState(
            data: model.data, today: model.today, content: WidgetContent(data: model.data, today: model.today, order: .byImportance))
        if Demo.showsLockScreen {
            VStack(spacing: 24) {
                LockScreenRows(rows: LockScreenAttributes.ContentState(data: model.data, today: model.today).rows)
                    .background(Color.black.opacity(0.65), in: .rect(cornerRadius: 24))
                    .padding(.horizontal, 14)
                HStack(spacing: 8) {
                    ForEach([7, 4, 1, 0, -1], id: \.self) { renewalCircle($0) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.green)
        } else {
            widgets(state)
        }
    }

    private func renewalCircle(_ left: Int) -> some View {
        RenewalCircle(end: model.today + left, today: model.today).frame(width: 76, height: 76)
    }

    private func widgets(_ state: WidgetState) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 24) {
                card(state, .systemSmall, 170, 170)
                VStack(alignment: .leading) {
                    TaskWidgetView(state: state, family: .accessoryInline)
                    TaskWidgetView(state: state, family: .accessoryRectangular).frame(width: 172, height: 76)
                    HStack {
                        TaskWidgetView(state: state, family: .accessoryCircular).frame(width: 76, height: 76)
                        renewalCircle(5)
                    }
                }
            }
            card(state, .systemMedium, 364, 170)
            card(state, .systemLarge, 364, 382)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.control)
    }

    private func card(_ state: WidgetState, _ family: WidgetFamily, _ width: Double, _ height: Double) -> some View {
        TaskWidgetView(state: state, family: family)
            .padding(16)
            .frame(width: width, height: height)
            .background { WidgetBackground(look: nil).clipShape(.rect(cornerRadius: 26)) }
    }
}
#endif
