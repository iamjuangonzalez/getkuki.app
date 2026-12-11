import SwiftUI
import SwiftData
import Charts

// MARK: - Cálculos (funciones puras, probadas en InsightsTests)

enum Insights {
    struct Slice: Identifiable { let name: String; let amount: Int; let color: Color; var id: String { name } }
    struct MonthTotals: Identifiable { let month: Date; let spent: Int; let income: Int; var id: Date { month } }
    struct Change: Identifiable { let name: String; let now: Int; let before: Int; var id: String { name }
        var percent: Int? { before > 0 ? Int((Double(now - before) / Double(before) * 100).rounded()) : nil }
    }

    static func inMonth(_ ms: [Movement], _ date: Date, cal: Calendar = .current) -> [Movement] {
        ms.filter { cal.isDate($0.date, equalTo: date, toGranularity: .month) }
    }

    static func spent(_ ms: [Movement]) -> Int { ms.reduce(0) { $0 + $1.spent } }
    static func income(_ ms: [Movement]) -> Int { ms.reduce(0) { $0 + $1.earned } }

    /// Gasto por categoría, de mayor a menor (las categorías propias cuentan aparte).
    static func byCategory(_ ms: [Movement]) -> [Slice] {
        Dictionary(grouping: ms.filter { $0.spent > 0 }, by: \.categoryName)
            .map { name, items in
                Slice(name: name, amount: items.reduce(0) { $0 + $1.spent },
                      color: items[0].categoryColor)
            }
            .sorted { $0.amount > $1.amount }
    }

    /// Totales de los últimos `count` meses, del más antiguo al actual.
    static func lastMonths(_ ms: [Movement], count: Int = 6, now: Date = .now, cal: Calendar = .current) -> [MonthTotals] {
        let start = cal.dateInterval(of: .month, for: now)!.start
        return (0..<count).reversed().map { back in
            let m = cal.date(byAdding: .month, value: -back, to: start)!
            let items = inMonth(ms, m, cal: cal)
            return MonthTotals(month: m, spent: spent(items), income: income(items))
        }
    }

    /// Gastos que se pagan una vez al mes: no se proyectan por día.
    static let fixed: Set<Category> = [.home, .subscriptions, .goals]

    /// Gasto proyectado a fin de mes: lo gastado + ritmo diario de gastos variables × días que faltan.
    /// Al inicio del mes (menos de 7 días) usa el ritmo de los últimos 30 días, si hay historia.
    /// `fixedToPay`: gastos fijos y cuotas de deudas que faltan por pagar este mes
    /// (ver `FixedExpense.stillToPay` y `Goal.stillToPay`).
    static func projectedSpend(_ all: [Movement], fixedToPay: Int = 0, now: Date = .now, cal: Calendar = .current) -> Int {
        let month = inMonth(all, now, cal: cal)
        let spentSoFar = spent(month)
        let day = cal.component(.day, from: now)
        let remaining = cal.range(of: .day, in: .month, for: now)!.count - day
        let variable: ([Movement]) -> Int = { spent($0.filter { $0.customCategory.isEmpty ? !fixed.contains($0.category) : true }) }

        var rate = Double(variable(month)) / Double(max(day, 1))
        if day < 7 {
            let from = cal.date(byAdding: .day, value: -30, to: now)!
            let lastDays = all.filter { $0.date >= from && $0.date <= now }
            let hasHistory = all.contains { $0.date < cal.dateInterval(of: .month, for: now)!.start }
            if hasHistory { rate = Double(variable(lastDays)) / 30 }
        }
        return spentSoFar + fixedToPay + Int((rate * Double(remaining)).rounded())
    }

    /// Cambios por categoría vs. los mismos días del mes anterior (del 1 al día de hoy), los más grandes primero.
    static func changes(_ ms: [Movement], now: Date = .now, cal: Calendar = .current) -> [Change] {
        let day = cal.component(.day, from: now)
        let upToDay: ([Movement]) -> [Movement] = { $0.filter { cal.component(.day, from: $0.date) <= day } }
        let thisMonth = Dictionary(uniqueKeysWithValues: byCategory(upToDay(inMonth(ms, now, cal: cal))).map { ($0.name, $0.amount) })
        let prevDate = cal.date(byAdding: .month, value: -1, to: now)!
        let lastMonth = Dictionary(uniqueKeysWithValues: byCategory(upToDay(inMonth(ms, prevDate, cal: cal))).map { ($0.name, $0.amount) })
        return Set(thisMonth.keys).union(lastMonth.keys)
            .map { Change(name: $0, now: thisMonth[$0] ?? 0, before: lastMonth[$0] ?? 0) }
            .filter { $0.before > 0 }
            .sorted { abs($0.now - $0.before) > abs($1.now - $1.before) }
    }

    /// Lugares donde más se gasta (por nombre), sin gastos fijos: lo que sí se puede ajustar.
    static func topPlaces(_ ms: [Movement], limit: Int = 5) -> [(name: String, amount: Int, count: Int)] {
        Dictionary(grouping: ms.filter { $0.amount < 0 && !($0.customCategory.isEmpty && fixed.contains($0.category)) }, by: \.title)
            .map { ($0.key, $0.value.reduce(0) { $0 - $1.amount }, $0.value.count) }
            .sorted { $0.1 > $1.1 }
            .prefix(limit)
            .map { (name: $0.0, amount: $0.1, count: $0.2) }
    }
}

// MARK: - Pantalla

struct AnalyticsView: View {
    @Query(sort: \Movement.date, order: .reverse) private var movements: [Movement]
    @Query private var fixed: [FixedExpense]
    @Query private var goals: [Goal]
    @Environment(\.dismiss) private var dismiss
    @State private var showDiagnosis = false

    var body: some View {
        let month = Insights.inMonth(movements, .now)
        let spent = Insights.spent(month)
        let income = Insights.income(month)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                summary(spent: spent, income: income)
                Button { showDiagnosis = true } label: {
                    DiagnosisRow(result: Diagnosis.evaluate(movements: movements, goals: goals, fixed: fixed))
                }
                .buttonStyle(.plain)
                projection(spent: spent, income: income)
                categories(month)
                limitsCard(month)
                trend
                comparison
                incomes(month)
                places(month)
                Text("Cálculos hechos en tu iPhone con tus movimientos. Son una guía, no asesoría financiera.")
                    .font(.kuki(12, .medium)).foregroundStyle(K.muted)
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
            .padding(20)
            .padding(.bottom, 20)
        }
        .background(K.bg)
        .sheet(isPresented: $showDiagnosis) { DiagnosisView() }
        .overlay(alignment: .top) {
            // Franja detrás del reloj para que el contenido no se superponga al bajar
            K.bg.ignoresSafeArea(edges: .top).frame(height: 0).allowsHitTesting(false)
        }
    }

    // MARK: Secciones

    private var header: some View {
        HStack(spacing: 14) {
            Mascot(size: 64).background(Circle().fill(K.mint))
            VStack(alignment: .leading, spacing: 0) {
                Text("Tu mes").font(.kuki(30, .black))
                Text(monthTitle)
                    .font(.kuki(14, .semibold)).foregroundStyle(K.muted)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .bold))
                    .frame(width: 40, height: 40).background(K.card, in: .circle)
                    .overlay(Circle().stroke(K.line, lineWidth: 1.5))
            }
            .accessibilityLabel("Cerrar")
        }
        .foregroundStyle(K.ink)
    }

    private func summary(spent: Int, income: Int) -> some View {
        let saved = income - spent
        let rate = income > 0 ? Int((Double(saved) / Double(income) * 100).rounded()) : nil
        return HStack(spacing: 10) {
            tile("Entró", income.money, K.mintSoft)
            tile("Gastaste", spent.money, K.yellow)
            tile(saved >= 0 ? "Ahorraste" : "Faltó", abs(saved).money, saved >= 0 ? Color(hex: 0xC9B6FF) : K.coral,
                 footnote: rate.map { "\($0)% de lo que entró" })
        }
    }

    private func tile(_ label: String, _ value: String, _ color: Color, footnote: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.kuki(12, .heavy)).opacity(0.75)
            Text(value).font(.kuki(17, .black)).lineLimit(1).minimumScaleFactor(0.55)
            if let footnote { Text(footnote).font(.kuki(10, .bold)).opacity(0.7).lineLimit(2) }
        }
        .foregroundStyle(K.inkDeep)
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .background(color, in: .rect(cornerRadius: 20))
    }

    private func projection(spent: Int, income: Int) -> some View {
        let toPay = FixedExpense.stillToPay(fixed, movements) + Goal.stillToPay(goals, movements)
        let projected = Insights.projectedSpend(movements, fixedToPay: toPay)
        let limit = income
        let diff = limit - projected
        return card(title: "Proyección a fin de mes", icon: "chart.line.uptrend.xyaxis") {
            Text("A este ritmo terminarás el mes gastando **\(projected.money)**.")
                .font(.kuki(16, .semibold))
            if toPay > 0 {
                Text("Incluye \(toPay.money) de gastos fijos y cuotas que faltan por pagar.")
                    .font(.kuki(13, .medium)).foregroundStyle(K.muted)
            }
            if limit > 0 {
                Text(diff >= 0 ? "Te sobrarían unos **\(diff.money)** 🎉" : "Te faltarían unos **\(abs(diff).money)**. Todavía puedes frenar 💪")
                    .font(.kuki(16, .semibold))
                    .foregroundStyle(diff >= 0 ? K.income : K.coral)
                KukiProgress(value: min(1, Double(spent) / Double(max(limit, 1))))
                Text("Llevas \(spent.money) de \(limit.money) que te entraron")
                    .font(.kuki(13, .medium)).foregroundStyle(K.muted)
            }
        }
    }

    @ViewBuilder
    private func categories(_ month: [Movement]) -> some View {
        let slices = Insights.byCategory(month)
        let total = max(slices.reduce(0) { $0 + $1.amount }, 1)
        card(title: "En qué se fue tu plata", icon: "chart.pie.fill") {
            if slices.isEmpty {
                empty("Anota gastos y aquí verás en qué se va tu plata.")
            } else {
                HStack(spacing: 18) {
                    Chart(slices) { s in
                        SectorMark(angle: .value("Monto", s.amount), innerRadius: .ratio(0.6), angularInset: 2)
                            .foregroundStyle(s.color)
                            .cornerRadius(4)
                    }
                    .frame(width: 130, height: 130)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(slices.prefix(5)) { s in
                            HStack(spacing: 8) {
                                Circle().fill(s.color).frame(width: 10, height: 10)
                                Text(s.name).font(.kuki(13, .bold)).lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(Int((Double(s.amount) / Double(total) * 100).rounded()))%")
                                    .font(.kuki(13, .heavy))
                            }
                        }
                    }
                }
            }
        }
    }

    /// Categorías con tope: cuánto llevas de cada una (solo si pusiste alguno).
    @ViewBuilder
    private func limitsCard(_ month: [Movement]) -> some View {
        let usage = CategoryLimit.usage(month)
        if !usage.isEmpty {
            card(title: "Tus topes", icon: "gauge.with.needle.fill") {
                VStack(spacing: 14) {
                    ForEach(usage) { u in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Image(systemName: u.icon).font(.system(size: 11, weight: .bold)).foregroundStyle(K.inkDeep)
                                    .frame(width: 24, height: 24).background(u.color, in: .rect(cornerRadius: 8))
                                Text(u.name).font(.kuki(14, .bold)).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(u.spent > u.limit ? "Te pasaste \((u.spent - u.limit).money)" : "Quedan \((u.limit - u.spent).money)")
                                    .font(.kuki(13, .heavy)).foregroundStyle(u.spent > u.limit ? K.coral : K.ink)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                            KukiProgress(value: min(1, Double(u.spent) / Double(u.limit)))
                            Text("\(u.spent.money) de \(u.limit.money)").font(.kuki(12, .medium)).foregroundStyle(K.muted)
                        }
                    }
                }
            }
        }
    }

    private var trend: some View {
        let months = Insights.lastMonths(movements)
        return card(title: "Últimos 6 meses", icon: "chart.bar.fill") {
            if months.allSatisfy({ $0.spent == 0 && $0.income == 0 }) {
                empty("Con un par de meses de datos verás tu tendencia aquí.")
            } else {
                Chart {
                    ForEach(months) { m in
                        BarMark(x: .value("Mes", m.month, unit: .month), y: .value("Monto", m.income))
                            .foregroundStyle(by: .value("Tipo", "Entró"))
                            .position(by: .value("Tipo", "Entró"))
                        BarMark(x: .value("Mes", m.month, unit: .month), y: .value("Monto", m.spent))
                            .foregroundStyle(by: .value("Tipo", "Gastaste"))
                            .position(by: .value("Tipo", "Gastaste"))
                    }
                }
                .chartForegroundStyleScale(["Entró": K.mint, "Gastaste": K.yellow])
                .chartXAxis {
                    AxisMarks(values: .stride(by: .month)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).locale(Locale(identifier: "es_CO")))
                    }
                }
                .chartYAxis {
                    AxisMarks { v in
                        AxisGridLine()
                        AxisValueLabel { if let n = v.as(Int.self) { Text(short(n)) } }
                    }
                }
                .frame(height: 190)
            }
        }
    }

    @ViewBuilder
    private var comparison: some View {
        let changes = Insights.changes(movements).prefix(3)
        if !changes.isEmpty {
            card(title: "Vs. el mes pasado", icon: "arrow.left.arrow.right") {
                ForEach(Array(changes)) { c in
                    HStack {
                        Text(c.name).font(.kuki(15, .bold))
                        Spacer()
                        if let p = c.percent {
                            Text(p <= 0 ? "\(p)% 🎉" : "+\(p)%")
                                .font(.kuki(15, .heavy))
                                .foregroundStyle(p <= 0 ? K.income : K.coral)
                        }
                    }
                }
                Text("Comparando con los mismos días del mes pasado.")
                    .font(.kuki(12, .medium)).foregroundStyle(K.muted)
            }
        }
    }

    @ViewBuilder
    private func incomes(_ month: [Movement]) -> some View {
        let items = month.filter { $0.amount > 0 }
        card(title: "Ingresos del mes", icon: "arrow.down.circle.fill") {
            if items.isEmpty {
                empty("Anota tus ingresos (Agregar → Ingreso) para verlos aquí.")
            } else {
                ForEach(items) { m in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.title).font(.kuki(15, .bold))
                            Text(m.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_CO"))))
                                .font(.kuki(12, .medium)).foregroundStyle(K.muted)
                        }
                        Spacer()
                        Text("+" + m.amount.money).font(.kuki(15, .heavy)).foregroundStyle(K.income)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func places(_ month: [Movement]) -> some View {
        let top = Insights.topPlaces(month)
        if !top.isEmpty {
            card(title: "Donde más gastas (sin fijos)", icon: "mappin.and.ellipse") {
                ForEach(Array(top.enumerated()), id: \.offset) { i, p in
                    HStack(spacing: 10) {
                        Text("\(i + 1)").font(.kuki(13, .black)).foregroundStyle(K.inkDeep)
                            .frame(width: 26, height: 26).background(K.yellow, in: .circle)
                        Text(p.name).font(.kuki(15, .bold)).lineLimit(1)
                        Text(p.count == 1 ? "1 vez" : "\(p.count) veces").font(.kuki(12, .medium)).foregroundStyle(K.muted)
                        Spacer()
                        Text(p.amount.money).font(.kuki(15, .heavy))
                    }
                }
            }
        }
    }

    // MARK: Ayudantes

    /// "diciembre de 2026" → "Diciembre de 2026"
    private var monthTitle: String {
        let s = Date.now.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "es_CO")))
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    private func card<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.kuki(17, .heavy))
            content()
        }
        .foregroundStyle(K.ink)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kukiCard()
    }

    private func empty(_ text: String) -> some View {
        Text(text).font(.kuki(14, .medium)).foregroundStyle(K.muted)
    }

    /// 1.250.000 → "1,3 M", 85.000 → "85 mil"
    private func short(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1f M", Double(n) / 1_000_000).replacingOccurrences(of: ".", with: ",") }
        if n >= 1_000 { return "\(n / 1_000) mil" }
        return "\(n)"
    }
}
