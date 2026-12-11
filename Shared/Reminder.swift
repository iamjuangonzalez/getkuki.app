import Foundation
import UserNotifications
import SwiftData

/// Notificaciones locales de Kuki. Las preferencias viven en el App Group (Ajustes).
enum Reminder {
    private static let ids = (0..<7).map { "reminder-\($0)" }
    /// Si dejas de abrir Kuki: después de los 7 diarios, unos pocos más espaciados y luego silencio.
    private static let winBack: [(day: Int, title: String, body: String)] = [
        (7, "Tu racha se apagó 🔥", "Vuelve y empieza otra. Anotar te toma 5 segundos."),
        (9, "¿Todo bien? 🐷", "Anota lo de hoy y mira cuánto te queda para el mes."),
        (13, "Kuki te extraña", "¿Cuánto llevas gastado este mes? Ábrelo y lo vemos juntos."),
        (20, "Tus cuentas te esperan 📒", "Un minuto basta para ponerte al día."),
        (29, "Aquí sigo cuando quieras 🐷", "Tus datos están guardados. Vuelve cuando quieras retomar."),
    ]
    private static var d: UserDefaults { Store.defaults }

    static var dailyOn: Bool { d.object(forKey: "reminderOn") as? Bool ?? true }
    static var budgetAlertsOn: Bool { d.object(forKey: "budgetAlerts") as? Bool ?? true }
    static var chargeAlertsOn: Bool { d.object(forKey: "chargeAlerts") as? Bool ?? true }
    static var weeklyOn: Bool { d.object(forKey: "weeklySummary") as? Bool ?? true }
    /// Minutos desde medianoche; por defecto 21:00.
    static var minuteOfDay: Int { d.object(forKey: "reminderMinute") as? Int ?? 21 * 60 }

    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// Aviso diario si ese día no anotaste nada: programa 7 días, saltando hoy si ya anotaste,
    /// y después los de "vuelve" (días 8, 10, 14, 21 y 30). Todo se reinicia cada vez que abres o anotas.
    static func reschedule(recordedToday: Bool, streak: Int = 0) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids + winBack.indices.map { "winback-\($0)" })
        guard dailyOn else { return }
        let cal = Calendar.current
        for (n, w) in winBack.enumerated() {
            guard let day = cal.date(byAdding: .day, value: w.day, to: .now) else { continue }
            var when = cal.dateComponents([.year, .month, .day], from: day)
            when.hour = minuteOfDay / 60
            when.minute = minuteOfDay % 60
            let title = n == 0 && streak > 1 ? "Tu racha de \(streak) días se apagó 🔥" : w.title
            send(id: "winback-\(n)", title: title, body: w.body,
                 at: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
        }
        for i in 0..<7 where !(i == 0 && recordedToday) {
            guard let day = cal.date(byAdding: .day, value: i, to: .now) else { continue }
            var when = cal.dateComponents([.year, .month, .day], from: day)
            when.hour = minuteOfDay / 60
            when.minute = minuteOfDay % 60
            send(id: ids[i], title: "¿Cómo te fue hoy? 🐷",
                 body: "Anota tus gastos, o si no gastaste nada, marca tu día sin gastos y no pierdas tu racha 🔥",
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

    /// Avisos a las 10 am: el día antes de cada cobro fijo, y 3 días antes y el día de cada cuota de deuda.
    static func scheduleCharges() {
        let ctx = ModelContext(Store.container)
        let items = (try? ctx.fetch(FetchDescriptor<FixedExpense>())) ?? []
        let goals = (try? ctx.fetch(FetchDescriptor<Goal>())) ?? []
        let movements = (try? ctx.fetch(FetchDescriptor<Movement>(predicate: #Predicate { $0.goalID != "" || $0.chargedDebtID != "" }))) ?? []
        let cal = Calendar.current
        var plans: [(id: String, title: String, body: String, fire: Date)] = []
        if chargeAlertsOn {
            for g in goals where g.target > g.progress(movements) {
                guard let due = g.nextPayment(after: .now, cal: cal), g.payment(movements, due: due, cal: cal) > 0,
                      !g.isPaid(due: due, movements, cal: cal) else { continue }
                for (n, before) in [3, 0].enumerated() {
                    guard let day = cal.date(byAdding: .day, value: -before, to: due),
                          let fire = cal.date(bySettingHour: 10, minute: 0, second: 0, of: day), fire > .now else { continue }
                    let title = before == 0 ? "Hoy se paga la cuota de \(g.name) 💳" : "En 3 días se paga la cuota de \(g.name)"
                    plans.append(("charge-debt-\(g.uid)-\(n)", title, "\(g.payment(movements, due: due, cal: cal).money). Pagarla a tiempo evita intereses de mora y cuida tu historial.", fire))
                }
            }
            for f in items {
                var after = Date.now
                for n in 0..<2 {
                    let due = f.nextDue(after: after, cal: cal)
                    after = cal.date(byAdding: .day, value: 1, to: due)!
                    guard let eve = cal.date(byAdding: .day, value: -1, to: due),
                          let fire = cal.date(bySettingHour: 10, minute: 0, second: 0, of: eve), fire > .now else { continue }
                    let body = f.kind == .subscription
                        ? "\(f.amount.money). ¿La sigues usando? Si no, cancélala desde Kuki."
                        : "\(f.amount.money)\(f.paymentMethod.isEmpty ? "" : " con \(f.paymentMethod)"). Que no se te pase 🐷"
                    plans.append(("charge-\(f.uid)-\(n)", "Mañana se cobra \(f.name) 🔔", body, fire))
                }
            }
        }
        // iOS guarda máximo 64 avisos pendientes; los diarios, los de "vuelve" y el semanal usan 13
        let next = plans.sorted { $0.fire < $1.fire }.prefix(40)
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("charge-") })
            for p in next {
                let when = cal.dateComponents([.year, .month, .day, .hour, .minute], from: p.fire)
                send(id: p.id, title: p.title, body: p.body, at: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
            }
        }
    }

    /// Avisa una sola vez por mes al gastar el 80% y el 100% de lo que te entró.
    static func checkSpending(spent: Int, income budget: Int) {
        guard budgetAlertsOn, budget > 0 else { return }
        let month = Date.now.formatted(.iso8601.year().month())
        if spent >= budget, !d.bool(forKey: "alert100-\(month)") {
            d.set(true, forKey: "alert100-\(month)")
            d.set(true, forKey: "alert80-\(month)")
            send(id: "budget", title: "Gastaste más de lo que te entró 😬",
                 body: "Llevas \((spent - budget).money) por encima. Tranqui, todavía puedes frenar.")
        } else if spent * 5 >= budget * 4, spent < budget, !d.bool(forKey: "alert80-\(month)") {
            d.set(true, forKey: "alert80-\(month)")
            send(id: "budget", title: "Ya gastaste el 80% de lo que te entró 👀",
                 body: "Te quedan \((budget - spent).money) para \(Stats.daysLeftInMonth()) días.")
        }
    }

    /// Avisa una vez por mes y categoría al llegar al 80% y al 100% de su tope.
    static func checkLimits(_ usage: [CategoryLimit.Usage]) {
        guard budgetAlertsOn else { return }
        let month = Date.now.formatted(.iso8601.year().month())
        for u in usage {
            let k = "limit-\(u.key)-\(month)"
            if u.spent >= u.limit, !d.bool(forKey: k + "-100") {
                d.set(true, forKey: k + "-100"); d.set(true, forKey: k + "-80")
                send(id: "limit-\(u.key)", title: "Llegaste al tope de \(u.name) 🛑",
                     body: u.spent > u.limit ? "Vas \((u.spent - u.limit).money) por encima de \(u.limit.money)." : "Ya gastaste los \(u.limit.money) de este mes.")
            } else if u.spent * 5 >= u.limit * 4, u.spent < u.limit, !d.bool(forKey: k + "-80") {
                d.set(true, forKey: k + "-80")
                send(id: "limit-\(u.key)", title: "\(u.name): vas en el 80% 👀",
                     body: "Te quedan \((u.limit - u.spent).money) de tu tope para \(Stats.daysLeftInMonth()) días.")
            }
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
