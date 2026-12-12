import Foundation
import Observation
import UIKit
import UserNotifications

/// Manages the optional daily Morning Weigh-In Reminder via `UNUserNotificationCenter`
/// and routes tapped notifications directly to the `+ Log Weight` sheet.
@Observable
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private enum Keys {
        static let enabled = "morningReminderEnabled"
        static let hour = "morningReminderHour"
        static let minute = "morningReminderMinute"
        static let requestIdentifier = "trendscale.morning.weighin"
    }

    var isEnabled: Bool
    var reminderHour: Int
    var reminderMinute: Int
    var authorizationStatus: UNAuthorizationStatus = .notDetermined
    var permissionDenied: Bool = false

    /// Observed by `ContentView` to immediately present `LogWeightSheet` when the user taps a reminder.
    var shouldOpenLogWeightSheet: Bool = false

    private override init() {
        let defaults = UserDefaults.standard
        self.isEnabled = defaults.bool(forKey: Keys.enabled)
        self.reminderHour = defaults.object(forKey: Keys.hour) as? Int ?? 7
        self.reminderMinute = defaults.object(forKey: Keys.minute) as? Int ?? 30
        super.init()
    }

    /// Call once at app launch (`TrendScaleApp.init`) so notification taps are always captured.
    func configureDelegate() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        refreshAuthorizationStatus()
    }

    var reminderDate: Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = reminderHour
        components.minute = reminderMinute
        return Calendar.current.date(from: components) ?? Date()
    }

    var formattedTime: String {
        reminderDate.formatted(date: .omitted, time: .shortened)
    }

    func refreshAuthorizationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                guard let self else { return }
                self.authorizationStatus = settings.authorizationStatus
                self.permissionDenied = (settings.authorizationStatus == .denied)
                if settings.authorizationStatus == .denied && self.isEnabled {
                    self.isEnabled = false
                    UserDefaults.standard.set(false, forKey: Keys.enabled)
                }
            }
        }
    }

    func setEnabled(_ enabled: Bool) {
        if !enabled {
            isEnabled = false
            permissionDenied = false
            UserDefaults.standard.set(false, forKey: Keys.enabled)
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Keys.requestIdentifier])
            return
        }

        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { [weak self] settings in
            guard let self else { return }
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                DispatchQueue.main.async {
                    self.authorizationStatus = settings.authorizationStatus
                    self.permissionDenied = false
                    self.isEnabled = true
                    UserDefaults.standard.set(true, forKey: Keys.enabled)
                    self.scheduleDailyReminder()
                }

            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    DispatchQueue.main.async {
                        self.authorizationStatus = granted ? .authorized : .denied
                        self.permissionDenied = !granted
                        self.isEnabled = granted
                        UserDefaults.standard.set(granted, forKey: Keys.enabled)
                        if granted {
                            self.scheduleDailyReminder()
                        }
                    }
                }

            case .denied:
                DispatchQueue.main.async {
                    self.authorizationStatus = .denied
                    self.permissionDenied = true
                    self.isEnabled = false
                    UserDefaults.standard.set(false, forKey: Keys.enabled)
                }

            @unknown default:
                DispatchQueue.main.async {
                    self.isEnabled = false
                    UserDefaults.standard.set(false, forKey: Keys.enabled)
                }
            }
        }
    }

    func updateTime(_ date: Date) {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        let newHour = comps.hour ?? 7
        let newMinute = comps.minute ?? 30
        reminderHour = newHour
        reminderMinute = newMinute
        UserDefaults.standard.set(newHour, forKey: Keys.hour)
        UserDefaults.standard.set(newMinute, forKey: Keys.minute)

        if isEnabled {
            scheduleDailyReminder()
        }
    }

    func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        DispatchQueue.main.async {
            UIApplication.shared.open(url)
        }
    }

    private func scheduleDailyReminder() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Keys.requestIdentifier])

        let content = UNMutableNotificationContent()
        content.title = "Morning Weigh-In"
        content.body = "Tap to log today's scale weight and keep your moving average sharp."
        content.sound = .default
        content.userInfo = ["action": "logWeight"]

        var dateComponents = DateComponents()
        dateComponents.hour = reminderHour
        dateComponents.minute = reminderMinute

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(
            identifier: Keys.requestIdentifier,
            content: content,
            trigger: trigger
        )
        center.add(request)
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            DispatchQueue.main.async {
                self.shouldOpenLogWeightSheet = true
            }
        }
        completionHandler()
    }
}
