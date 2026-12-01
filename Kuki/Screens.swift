import SwiftUI
import SwiftData

// MARK: - Movimientos (pantalla grande desde "Ver todo")

struct MovementsView: View {
    // ponytail: filtra en memoria todos los movimientos; pasar a #Predicate por rango si hay miles
    @Query(sort: \Movement.date, order: .reverse) private var movements: [Movement]

    enum Period: String, CaseIterable, Identifiable {
        case month = "Este mes", lastMonth = "Mes pasado", week = "Últimos 7 días", year = "Este año", all = "Todo", custom = "Personalizado"
        var id: String { rawValue }
    }
    enum Kind: String, CaseIterable, Identifiable {
        case all = "Todo", expenses = "Gastos", income = "Ingresos"
        var id: String { rawValue }
    }

    @State private var query = ""
    @State private var period: Period = .month
    @State private var kind: Kind = .all
    @State private var category: String? // rawValue de Category o id de CustomCategory
    @State private var method: String?
    @State private var from = Calendar.current.date(byAdding: .day, value: -30, to: .now)!
    @State private var to = Date.now

    private let customs = CustomCategory.all
    private let methods = Store.paymentMethods

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                SheetHeader(title: "Movimientos")
                searchField
                filters
                if period == .custom { dateRange }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    summary
                    if filtered.isEmpty {
                        emptyState
                    } else {
                        ForEach(days, id: \.day) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(dayTitle(group.day)).font(.kuki(15, .heavy)).foregroundStyle(K.ink)
                                    Spacer()
                                    Text(dayTotal(group.items)).font(.kuki(14, .bold)).foregroundStyle(K.muted)
                                }
                                .padding(.horizontal, 4)
                                MovementList(items: group.items)
                            }
                        }
                        Text("Desliza un movimiento a la izquierda para eliminarlo")
                            .font(.kuki(13, .medium))
                            .foregroundStyle(K.muted)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
                .animation(.snappy, value: filtered.count)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(K.bg)
        .overlay(alignment: .bottom) { UndoToastView().padding(.bottom, 12) }
    }

    // MARK: Piezas

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .bold)).foregroundStyle(K.muted)
            TextField("Buscar, ej. uber, mercado…", text: $query)
                .font(.kuki(16, .semibold))
                .foregroundStyle(K.ink)
                .submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(K.muted)
                }
                .accessibilityLabel("Borrar búsqueda")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .kukiCard(radius: 20)
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Periodo", selection: $period) { ForEach(Period.allCases) { Text($0.rawValue).tag($0) } }
                } label: { chip(icon: "calendar", text: period.rawValue, active: period != .month) }

                Menu {
                    Picker("Tipo", selection: $kind) { ForEach(Kind.allCases) { Text($0.rawValue).tag($0) } }
                } label: { chip(icon: "arrow.up.arrow.down", text: kind == .all ? "Tipo" : kind.rawValue, active: kind != .all) }

                Menu {
                    Button("Todas") { category = nil }
                    Divider()
                    ForEach(Category.allCases, id: \.self) { c in
                        Button { category = c.rawValue } label: { Label(c.name, systemImage: c.icon) }
                    }
                    if !customs.isEmpty {
                        Divider()
                        ForEach(customs) { c in Button("\(c.emoji) \(c.name)") { category = c.id } }
                    }
                } label: { chip(icon: "square.grid.2x2", text: categoryName ?? "Categoría", active: category != nil) }

                if !methods.isEmpty {
                    Menu {
                        Button("Todos") { method = nil }
                        Divider()
                        ForEach(methods, id: \.self) { m in Button(m) { method = m } }
                    } label: { chip(icon: "creditcard", text: method ?? "Medio de pago", active: method != nil) }
                }

                if isFiltered {
                    Button("Limpiar") { clear() }
                        .font(.kuki(14, .bold))
                        .foregroundStyle(K.coral)
                        .padding(.horizontal, 8)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -20)
    }

    private func chip(icon: String, text: String, active: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold))
            Text(text).font(.kuki(14, .bold)).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
        }
        .foregroundStyle(active ? K.onButton : K.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(active ? K.button : K.card, in: .capsule)
        .overlay(Capsule().stroke(active ? K.button : K.line, lineWidth: 1.5))
    }

    private var dateRange: some View {
        HStack {
            DatePicker("Desde", selection: $from, displayedComponents: .date)
            DatePicker("Hasta", selection: $to, in: from..., displayedComponents: .date)
        }
        .labelsHidden()
        .font(.kuki(14, .semibold))
        .tint(K.ink)
        .padding(10)
        .frame(maxWidth: .infinity)
        .kukiCard(radius: 18)
    }

    private var summary: some View {
        let spent = filtered.filter { $0.amount < 0 }.reduce(0) { $0 - $1.amount }
        let income = filtered.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }
        return HStack(spacing: 0) {
            stat("Gastaste", spent.money, K.ink)
            Rectangle().fill(K.line).frame(width: 1, height: 40)
            stat("Entró", income.money, K.income)
            Rectangle().fill(K.line).frame(width: 1, height: 40)
            stat("Movimientos", "\(filtered.count)", K.ink)
        }
        .padding(.vertical, 14)
        .kukiCard()
    }

    private func stat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text(label).font(.kuki(12, .semibold)).foregroundStyle(K.muted)
            Text(value).font(.kuki(17, .black)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text(Pet.current.emoji).font(.system(size: 44))
            Text(movements.isEmpty ? "Aún no hay movimientos" : "Nada con estos filtros")
                .font(.kuki(17)).foregroundStyle(K.ink)
            if isFiltered {
                Button("Limpiar filtros") { clear() }.font(.kuki(15, .bold)).foregroundStyle(K.ink)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .kukiCard()
    }

    // MARK: Lógica de filtros

    private var range: ClosedRange<Date>? {
        let cal = Calendar.current
        let now = Date.now
        switch period {
        case .month: return cal.dateInterval(of: .month, for: now).map { $0.start...$0.end }
        case .lastMonth:
            let last = cal.date(byAdding: .month, value: -1, to: now)!
            return cal.dateInterval(of: .month, for: last).map { $0.start...$0.end }
        case .week: return cal.startOfDay(for: cal.date(byAdding: .day, value: -6, to: now)!)...now
        case .year: return cal.dateInterval(of: .year, for: now).map { $0.start...$0.end }
        case .all: return nil
        case .custom:
            let end = cal.date(bySettingHour: 23, minute: 59, second: 59, of: max(from, to))!
            return cal.startOfDay(for: min(from, to))...end
        }
    }

    private var filtered: [Movement] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let r = range
        return movements.filter { m in
            if let r, !r.contains(m.date) { return false }
            switch kind {
            case .expenses where m.amount >= 0: return false
            case .income where m.amount <= 0: return false
            default: break
            }
            if let category, !(m.customCategory == category || (m.customCategory.isEmpty && m.category.rawValue == category)) { return false }
            if let method, m.paymentMethod != method { return false }
            if !q.isEmpty, !m.title.lowercased().contains(q), !m.categoryName.lowercased().contains(q),
               !m.paymentMethod.lowercased().contains(q) { return false }
            return true
        }
    }

    private var days: [(day: Date, items: [Movement])] {
        let cal = Calendar.current
        return Dictionary(grouping: filtered) { cal.startOfDay(for: $0.date) }
            .map { ($0.key, $0.value) }
            .sorted { $0.day > $1.day }
    }

    private var isFiltered: Bool {
        period != .month || kind != .all || category != nil || method != nil || !query.isEmpty
    }

    private var categoryName: String? {
        guard let category else { return nil }
        if let c = Category(rawValue: category) { return c.name }
        return customs.first { $0.id == category }.map { "\($0.emoji) \($0.name)" }
    }

    private func clear() {
        withAnimation(.snappy) {
            query = ""; period = .month; kind = .all; category = nil; method = nil
        }
    }

    private func dayTitle(_ day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Hoy" }
        if cal.isDateInYesterday(day) { return "Ayer" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "es_CO"))).capitalized
    }

    private func dayTotal(_ items: [Movement]) -> String {
        let spent = items.filter { $0.amount < 0 }.reduce(0) { $0 - $1.amount }
        let income = items.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }
        return [spent > 0 ? "-\(spent.money)" : nil, income > 0 ? "+\(income.money)" : nil]
            .compactMap { $0 }.joined(separator: "  ")
    }
}

// MARK: - Metas (llega en el paso 3)

struct GoalsPlaceholder: View {
    var body: some View {
        VStack(spacing: 10) {
            Text("🎯").font(.system(size: 52))
            Text("Tus metas llegan pronto").font(.kuki(20)).foregroundStyle(K.ink)
            Text("Ahorros, deudas y sugerencias de Kuki para tu plata.")
                .font(.kuki(14, .medium)).foregroundStyle(K.muted).multilineTextAlignment(.center)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(K.bg)
    }
}
