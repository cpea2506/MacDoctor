import MacDoctorCore
import UserNotifications

/// Posts a Nudge as a notification. Permission is requested only when the user turns nudges on.
enum NudgeDelivery {
    static func requestPermission() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert]) { _, _ in }
    }

    static func post(_ nudge: Nudge) {
        let content = UNMutableNotificationContent()
        content.title = nudge.title
        content.body = nudge.body
        let request = UNNotificationRequest(
            identifier: nudge.id,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
