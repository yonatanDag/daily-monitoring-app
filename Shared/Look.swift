import SwiftUI
import UIKit

enum WidgetKind {
    static let tasks = "tasks"
    static let renewal = "renewal"
}

/// Links from the widget into the app. They never leave the phone.
enum TaskLink {
    static let scheme = "hamesimot"

    static func url(_ taskID: String) -> URL? {
        var parts = URLComponents()
        parts.scheme = scheme
        parts.host = "task"
        parts.queryItems = [URLQueryItem(name: "id", value: taskID)]
        return parts.url
    }

    /// Opens the sheet for a new task.
    static let add = URL(string: "\(scheme)://add")

    static func isAdd(_ url: URL) -> Bool { url.scheme == scheme && url.host() == "add" }

    /// Opens what waits for an answer.
    static let waiting = URL(string: "\(scheme)://waiting")

    static func isWaiting(_ url: URL) -> Bool { url.scheme == scheme && url.host() == "waiting" }

    static func taskID(_ url: URL) -> String? {
        guard url.scheme == scheme, url.host() == "task" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value
    }
}

extension Color {
    static let screen = Color(light: 0xF2F2F7, dark: 0x000000)
    static let card = Color(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let sheet = Color(light: 0xF2F2F7, dark: 0x1C1C1E)
    static let sheetCard = Color(light: 0xFFFFFF, dark: 0x2C2C2E)
    static let mainText = Color(light: 0x000000, dark: 0xFFFFFF)
    static let secondText = Color(light: 0x63636A, dark: 0xA1A1A8)
    static let line = Color(light: 0xE6E6EB, dark: 0x38383A)
    static let control = Color(light: 0xE4E4EA, dark: 0x3A3A3D)
    static let ringTrack = Color(light: 0xDCDCE3, dark: 0x3A3A3D)
    static let accent = Color(light: 0x0B66E4, dark: 0x4AA3FF)
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x00182F)
    static let delete = Color(light: 0xC4281C, dark: 0xFF7A70)

    /// What waits long, and what came back to be checked.
    static let waiting = Color(light: 0xB93A08, dark: 0xFF8A4C)

    fileprivate init(light: UInt32, dark: UInt32) {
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

extension View {
    /// Draws in the chosen look, or as the iPhone when there is none.
    @ViewBuilder func look(_ look: WidgetLook?) -> some View {
        if let look { environment(\.colorScheme, look == .light ? .light : .dark) } else { self }
    }
}

/// White, deep blue or black.
struct WidgetBackground: View {
    let look: WidgetLook?

    var body: some View {
        Surface(isBlack: look == .black).look(look)
    }

    private struct Surface: View {
        let isBlack: Bool
        @Environment(\.colorScheme) private var scheme

        var body: some View {
            if scheme == .light {
                Color.card
            } else if isBlack {
                Color.black
            } else {
                LinearGradient(
                    colors: [Color(light: 0x1B2D57, dark: 0x1B2D57), Color(light: 0x0A1226, dark: 0x0A1226)],
                    startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

enum ListColor {
    private static let palette = [
        Color(light: 0x0B66E4, dark: 0x4AA3FF),
        Color(light: 0x1F7A38, dark: 0x4CC26A),
        Color(light: 0x0F766E, dark: 0x3DBFB3),
        Color(light: 0xC2410C, dark: 0xFF8A4C),
        Color(light: 0xB4236A, dark: 0xFF6FA8),
        Color(light: 0x8A5A00, dark: 0xD9A53A),
        Color(light: 0x5B5B66, dark: 0xA6A6B0),
    ]
    static let names = ["כחול", "ירוק", "טורקיז", "כתום", "ורוד", "זהב", "אפור"]
    static let count = 7
    /// The general list has no color of its own.
    static let general = palette[6]

    static func color(_ index: Int) -> Color {
        palette.indices.contains(index) ? palette[index] : general
    }
}

extension AppData {
    func color(ofList id: String?) -> Color {
        list(id).map { ListColor.color($0.color) } ?? ListColor.general
    }
}

/// The mark inside a done circle is cut out, so it stays visible on tinted Home Screens too.
struct DoneCircle: View {
    let isDone: Bool
    let color: Color
    let size: CGFloat

    var body: some View {
        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
            .resizable()
            .frame(width: size, height: size)
            .foregroundStyle(color)
    }
}
