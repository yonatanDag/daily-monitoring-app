import UserNotifications

/// Shows a reminder also while the app is open, and opens its task when it is tapped.
@MainActor
final class ReminderTaps: NSObject, UNUserNotificationCenterDelegate {
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
    }

    // The versions with a completion handler, because iOS expects its call on the thread it used.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let id = response.notification.request.content.userInfo["task"] as? String {
            Task { @MainActor in model.openTask(id) }
        }
        completionHandler()
    }
}
