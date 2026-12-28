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
        if Renewal.isRenewal(response.notification.request.identifier) {
            let isDone = response.actionIdentifier == Renewal.doneAnswer
            nonisolated(unsafe) let finish = completionHandler
            Task { @MainActor in
                if isDone { await model.renewed() } else { model.showRenewal() }
                finish()
            }
            return
        }
        if WaitingNotice.isNotice(response.notification.request.identifier) {
            Task { @MainActor in model.showWaiting() }
            completionHandler()
            return
        }
        if let answer = Reminders.Answer(rawValue: response.actionIdentifier) {
            let id = response.notification.request.identifier
            // iOS may stop the app as soon as the handler is called, so the work comes first. It is called on the main thread.
            nonisolated(unsafe) let finish = completionHandler
            Task { @MainActor in
                await model.answer(answer, to: id)
                finish()
            }
            return
        }
        if let id = response.notification.request.content.userInfo["task"] as? String {
            Task { @MainActor in model.openTask(id) }
        }
        completionHandler()
    }
}
