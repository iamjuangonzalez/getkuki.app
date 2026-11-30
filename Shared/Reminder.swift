import Foundation
import UserNotifications

/// Notificaciones locales de Kuki. Las preferencias viven en el App Group (Ajustes).
enum Reminder {
    private static let ids = (0..<7).map { "reminder-\($0)" }
    private static var d: UserDefaults { Store.defaults }

    static var dailyOn: Bool { d.object(forKey: "reminderOn") as? Bool ?? true }
    static var budgetAlertsOn: Bool { d.object(forKey: "budgetAlerts") as? Bool ?? true }
    static var weeklyOn: Bool { d.object(forKey: "weeklySummary") as? Bool ?? true }
    /// Minutos desde medianoche; por defecto 21:00.
    static var minuteOfDay: Int { d.object(forKey: "reminderMinute") as? Int ?? 21 * 60 }

    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// Aviso diario si ese día no anotaste nada: programa 7 días, saltando hoy si ya anotaste.
    // ponytail: si no abres la app en 7 días se acaban los avisos; push desde servidor si eso importa
    static func reschedule(recordedToday: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard dailyOn else { return }
        let cal = Calendar.current
        for i in 0..<7 where !(i == 0 && recordedToday) {
            guard let day = cal.date(byAdding: .day, value: i, to: .now) else { continue }
            var when = cal.dateComponents([.year, .month, .day], from: day)
            when.hour = minuteOfDay / 60
            when.minute = minuteOfDay % 60
            send(id: ids[i], title: "¿Cómo te fue hoy? 🐷",
                 body: "Anota tus gastos en 5 segundos y no pierdas tu racha 🔥",
                 at: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
        }
    }

    /// Recordatorio de revisar la semana, los domingos a las 7 pm.
    static func scheduleWeekly() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["weekly"])
        guard weeklyOn else { return }
        send(id: "weekly", title: "Tu semana con Kuki 🐷", body: "Mira en qué se fue tu plata esta semana.",
             at: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 19, weekday: 1), repeats: true))
    }

    /// Avisa una sola vez por mes al llegar al 80% y al 100% del presupuesto.
    static func checkBudget(spent: Int, budget: Int) {
        guard budgetAlertsOn, budget > 0 else { return }
        let month = Date.now.formatted(.iso8601.year().month())
        if spent >= budget, !d.bool(forKey: "alert100-\(month)") {
            d.set(true, forKey: "alert100-\(month)")
            d.set(true, forKey: "alert80-\(month)")
            send(id: "budget", title: "Te pasaste del presupuesto 😬",
                 body: "Llevas \((spent - budget).money) por encima. Tranqui, todavía puedes frenar.")
        } else if spent * 5 >= budget * 4, spent < budget, !d.bool(forKey: "alert80-\(month)") {
            d.set(true, forKey: "alert80-\(month)")
            send(id: "budget", title: "Ya usaste el 80% del presupuesto 👀",
                 body: "Te quedan \((budget - spent).money) para \(Stats.daysLeftInMonth()) días.")
        }
    }

    private static func send(id: String, title: String, body: String, at trigger: UNNotificationTrigger? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
