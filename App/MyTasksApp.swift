import SwiftUI

@main
struct MyTasksApp: App {
    var body: some Scene {
        WindowGroup {
            TaskScreen()
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "he_IL"))
        }
    }
}
