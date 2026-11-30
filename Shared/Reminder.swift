import Foundation
import UserNotifications

/// Aviso a las 9 pm si ese día no anotaste nada.
enum Reminder {
    private static let ids = (0..<7).map { "reminder-\($0)" }

    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// Programa los próximos 7 días a las 21:00, saltando hoy si ya anotaste.
    // ponytail: si no abres la app en 7 días se acaban los avisos; push desde servidor si eso importa
    static func reschedule(recordedToday: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        let cal = Calendar.current
        for i in 0..<7 where !(i == 0 && recordedToday) {
            guard let day = cal.date(byAdding: .day, value: i, to: .now) else { continue }
            var when = cal.dateComponents([.year, .month, .day], from: day)
            when.hour = 21

            let content = UNMutableNotificationContent()
            content.title = "¿Cómo te fue hoy? 🐷"
            content.body = "Anota tus gastos en 5 segundos y no pierdas tu racha 🔥"
            content.sound = .default
            center.add(UNNotificationRequest(identifier: ids[i], content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}
