import SwiftUI

@main
struct MyTasksApp: App {
    @State private var model = AppModel.launch()

    var body: some Scene {
        WindowGroup {
            content
                .environment(model)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "he_IL"))
                .environment(\.calendar, .gregorianHere)
                .tint(Color.accent)
        }
    }

    @ViewBuilder private var content: some View {
        #if DEBUG
        if Demo.showsWidgets { DemoWidgets() } else { RootView() }
        #else
        RootView()
        #endif
    }
}
