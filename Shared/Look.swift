import SwiftUI
import UIKit

enum WidgetKind {
    static let tasks = "tasks"
}

extension Color {
    static let screen = Color(light: 0xF2F2F7, dark: 0x000000)
    static let card = Color(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let mainText = Color(light: 0x000000, dark: 0xFFFFFF)
    static let secondText = Color(light: 0x63636A, dark: 0xA1A1A8)
    static let accent = Color(light: 0x0B66E4, dark: 0x4AA3FF)

    private init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

enum DateText {
    private static let days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    static func weekday(_ date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        days[calendar.component(.weekday, from: date) - 1]
    }

    static func day(_ date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        String(calendar.component(.day, from: date))
    }
}

/// The mark inside a done circle is cut out, so it stays visible on tinted Home Screens too.
struct DoneCircle: View {
    let isDone: Bool
    let size: CGFloat

    var body: some View {
        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
            .resizable()
            .frame(width: size, height: size)
            .foregroundStyle(Color.accent)
    }
}
