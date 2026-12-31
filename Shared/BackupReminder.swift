import Foundation

/// The tasks are saved only on the phone, so the app asks for a backup once a week.
enum BackupReminder {
    /// Both days are saved as text, and empty when there is none.
    static func isDue(last: String, snoozed: String, today: Day) -> Bool {
        guard snoozed != today.iso else { return false }
        guard let day = Day(iso: last) else { return true }
        return today.number - day.number >= 7
    }
}
