import AnchorCore
import Foundation
import UserNotifications

/// Local notifications for hold events.
enum HoldNotifier {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func post(_ event: HoldEvent) {
        let content = UNMutableNotificationContent()
        switch event {
        case .dropped:
            content.title = "Точка слетела"
            content.body = "Пытаюсь восстановить. Проверь, что LocalDevVPN подключён."
        case .restored:
            content.title = "Точка восстановлена"
            content.body = "Подменённая геолокация снова держится."
        case .cellularHint:
            content.title = "Не получается подключиться по мобильной сети"
            content.body = "Включи и выключи авиарежим или подключись к Wi‑Fi."
        }
        content.sound = .default
        let request = UNNotificationRequest(identifier: "anchor.\(event)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
