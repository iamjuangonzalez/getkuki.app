import SwiftUI
import SwiftData

// MARK: - Pestaña Metas

struct GoalsView: View {
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query private var fixed: [FixedExpense]
    @Query(sort: \Movement.date, order: .reverse) private var movements: [Movement]

    @State private var editing: GoalDraft?
    @State private var contributing: Contribution?
    @State private var detail: Goal?
    @State private var showPro = false
    @State private var simulatingPurchase = false
    #if DEBUG
    @State private var showDebtPlan = Demo.on && Demo.openDebtPlan
    #else
    @State private var showDebtPlan = false
    #endif
    @AppStorage("isPro", store: Store.defaults) private var isPro = false

    /// Plan gratis: hasta 2 metas. PRO: ilimitadas.
    private var canAdd: Bool { isPro || Pro.counted(goals) < Pro.freeGoals }
    private func newGoal(_ draft: GoalDraft = GoalDraft()) {
        if canAdd { editing = draft } else { showPro = true }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Metas").font(.kuki(32, .black)).foregroundStyle(K.ink)
                    Spacer()
                    Button { newGoal() } label: {
                        Image(systemName: "plus").font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(K.onButton).frame(width: 44, height: 44).background(K.button, in: .circle)
                    }
                    .accessibilityLabel("Nueva meta")
                }
                .padding(.top, 8)

                suggestions

                if goals.isEmpty {
                    templates
                    purchaseButton
                } else {
                    section("Deudas", goals.filter { $0.kind == .debt })
                    if goals.contains(where: { $0.kind == .debt }) { debtPlanButton }
                    purchaseButton
                    section("Ahorros", goals.filter { $0.kind == .saving })
                    if !isPro { freeLimitNote }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(K.bg)
        .sheet(item: $editing) { GoalEditor(draft: $0) }
        .sheet(item: $contributing) { ContributeSheet(contribution: $0).presentationDetents([.large]) }
        .sheet(item: $detail) { GoalDetail(goal: $0) }
        .sheet(isPresented: $showPro) { ProView() }
        .sheet(isPresented: $simulatingPurchase) { PurchaseSimView(surplus: plan.surplus) }
        .sheet(isPresented: $showDebtPlan) { DebtPlanView(suggestedExtra: plan.suggestions.first.map { _ in plan.available } ?? 0) }
    }

    private var debtPlanButton: some View {
        toolRow(icon: "chart.line.downtrend.xyaxis", color: K.yellow, title: "Plan de pago",
                subtitle: "Cuándo sales de deudas y a cuál abonar primero") { showDebtPlan = true }
    }

    private var purchaseButton: some View {
        toolRow(icon: "creditcard", color: K.mintSoft, title: "Simular una compra",
                subtitle: "Cuánto te cuesta a cuotas antes de pasar la tarjeta") { simulatingPurchase = true }
    }

    private func toolRow(icon: String, color: Color, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(K.inkDeep)
                    .frame(width: 40, height: 40).background(color, in: .rect(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.kuki(16, .heavy)).foregroundStyle(K.ink)
                    Text(subtitle).font(.kuki(13, .medium)).foregroundStyle(K.muted)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(K.muted)
            }
            .padding(14)
            .kukiCard(radius: 22)
        }
        .buttonStyle(.plain)
    }

    private var freeLimitNote: some View {
        Button { showPro = true } label: {
            HStack(spacing: 10) {
                Image(systemName: canAdd ? "target" : "lock.fill").font(.system(size: 15, weight: .bold))
                Text(canAdd
                     ? "Plan gratis: \(Pro.counted(goals)) de \(Pro.freeGoals) metas. Con PRO son ilimitadas."
                     : "Usaste tus \(Pro.freeGoals) metas gratis. Con Kuki PRO creas todas las que quieras ✨")
                    .font(.kuki(13, .semibold))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
            }
            .foregroundStyle(K.inkDeep)
            .padding(14)
            .background(K.yellow.opacity(canAdd ? 0.45 : 1), in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    // MARK: Sugerencias de Kuki

    private var plan: Planner.Plan { Planner.thisMonth(movements: movements, goals: goals, fixed: fixed) }

    private var suggestions: some View {
        let p = plan
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Mascot(size: 54).background(Circle().fill(K.mintSoft))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Kuki sugiere").font(.kuki(13, .heavy)).opacity(0.7)
                    Text(p.headline).font(.kuki(16, .bold)).fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(p.suggestions) { s in
                HStack(spacing: 10) {
                    Text(s.text).font(.kuki(14, .semibold)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if let g = goals.first(where: { $0.uid == s.goalID }) {
                        Button("Abonar") { contributing = Contribution(goal: g, suggested: s.amount) }
                            .font(.kuki(14, .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(K.inkDeep, in: .capsule)
                    }
                }
                .padding(12)
                .background(.white.opacity(0.55), in: .rect(cornerRadius: 16))
            }
            Text("Según cómo vas este mes. Son sugerencias, no asesoría financiera.")
                .font(.kuki(11, .medium)).opacity(0.6)
        }
        .foregroundStyle(K.inkDeep)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(K.mint, in: .rect(cornerRadius: 26))
    }

    // MARK: Listas

    @ViewBuilder
    private func section(_ title: String, _ items: [Goal]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title.uppercased()).font(.kuki(12, .heavy)).foregroundStyle(K.muted).padding(.leading, 4)
                ForEach(items) { g in
                    Button { detail = g } label: { GoalCard(goal: g, progress: g.progress(movements)) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private var templates: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("¿Para qué quieres ahorrar o qué quieres pagar?").font(.kuki(17, .heavy)).foregroundStyle(K.ink)
            let options: [(String, String, Goal.Kind, Int)] = [
                ("airplane", "Viaje", .saving, 0x9CC3FF), ("lifepreserver.fill", "Fondo de emergencia", .saving, 0x8BE5B6),
                ("laptopcomputer", "Computador", .saving, 0xC9B6FF), ("creditcard.fill", "Tarjeta de crédito", .debt, 0xFFB8A3),
                ("building.columns.fill", "Préstamo", .debt, 0xFFD43B), ("motorcycle", "Cuota de la moto", .debt, 0xFFC2DD),
            ]
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(options, id: \.1) { o in
                    Button { newGoal(GoalDraft(kind: o.2, name: o.1, icon: o.0, hex: o.3)) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: o.0).font(.system(size: 18, weight: .bold)).foregroundStyle(K.inkDeep)
                                .frame(width: 40, height: 40).background(Color(hex: UInt(o.3)), in: .rect(cornerRadius: 13))
                            Text(o.1).font(.kuki(15, .bold)).foregroundStyle(K.ink).lineLimit(2, reservesSpace: true) // misma altura en las dos columnas
                            Text(o.2 == .debt ? "Deuda" : "Ahorro").font(.kuki(12, .semibold)).foregroundStyle(K.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .kukiCard(radius: 20)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Kuki te dirá cuánto abonar cada mes según lo que te vaya sobrando.")
                .font(.kuki(13, .medium)).foregroundStyle(K.muted)
        }
    }
}

// MARK: - Tarjeta de una meta

struct GoalCard: View {
    let goal: Goal
    let progress: Int

    var body: some View {
        let pct = goal.target > 0 ? max(0, min(1, Double(progress) / Double(goal.target))) : 0
        let remaining = max(0, goal.target - progress)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: goal.symbol).font(.system(size: 20, weight: .bold)).foregroundStyle(K.inkDeep)
                    .frame(width: 48, height: 48)
                    .background(goal.color, in: .rect(cornerRadius: 15))
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.name).font(.kuki(17)).foregroundStyle(K.ink).lineLimit(1)
                    Text(subtitle(remaining: remaining)).font(.kuki(13, .medium)).foregroundStyle(K.muted).lineLimit(2)
                }
                Spacer()
                Text("\(Int(pct * 100))%").font(.kuki(18, .black)).foregroundStyle(K.ink)
            }
            KukiProgress(value: pct)
            HStack {
                Text(goal.kind == .debt ? "Pagado \(max(0, progress).money)" : "Llevas \(progress.money)")
                Spacer()
                Text(goal.kind == .debt ? "Debes \(remaining.money)" : "meta \(goal.target.money)")
            }
            .font(.kuki(13, .semibold)).foregroundStyle(K.muted)
        }
        .padding(16)
        .kukiCard()
    }

    private func subtitle(remaining: Int) -> String {
        if remaining == 0 { return goal.kind == .debt ? "¡Pagada! 🎉" : "¡Lograda! 🎉" }
        switch goal.kind {
        case .debt:
            var parts = ["Faltan \(remaining.money)"]
            if goal.interestRate > 0 { parts.append("\(goal.interestRate.formatted(.number.precision(.fractionLength(0...1))))% EA") }
            if goal.monthlyPayment > 0 {
                let months = Int((Double(remaining) / Double(goal.monthlyPayment)).rounded(.up))
                parts.append(months == 1 ? "1 cuota más" : "~\(months) cuotas")
            }
            if goal.paymentDay > 0 { parts.append("paga el \(goal.paymentDay)") }
            return parts.joined(separator: " · ")
        case .saving:
            if let d = goal.deadline {
                let need = Int((Double(remaining) / Double(Planner.monthsLeft(to: d, now: .now))).rounded(.up))
                return "\(need.money)/mes para el \(d.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_CO"))))"
            }
            return "Faltan \(remaining.money)"
        }
    }
}

// MARK: - Detalle

struct GoalDetail: View {
    let goal: Goal
    @Query(sort: \Movement.date, order: .reverse) private var movements: [Movement]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var contributing: Contribution?
    @State private var editing: GoalDraft?
    @State private var confirmDelete = false
    @State private var simulating = false
    @State private var updatingBalance = false

    var body: some View {
        let abonos = movements.filter { $0.goalID == goal.uid }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: goal.name)
                GoalCard(goal: goal, progress: goal.progress(movements))
                if goal.type == .card { CardCycle(goal: goal, movements: movements) }
                Button(goal.kind == .debt ? "Abonar a la deuda" : "Abonar a la meta") {
                    let cuota = goal.payment(movements)
                    contributing = Contribution(goal: goal, suggested: cuota > 0 ? cuota : nil)
                }
                .buttonStyle(PrimaryButton())
                if goal.kind == .debt {
                    Button { simulating = true } label: {
                        Label("Simular abono: ¿reducir plazo o cuota?", systemImage: "arrow.left.arrow.right")
                            .font(.kuki(15, .bold)).foregroundStyle(K.ink)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .kukiCard(radius: 22)
                    }
                    .buttonStyle(.plain)
                }
                if goal.type == .card {
                    Button { updatingBalance = true } label: {
                        Label("Actualizar saldo con el del banco", systemImage: "arrow.triangle.2.circlepath")
                            .font(.kuki(15, .bold)).foregroundStyle(K.ink)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .kukiCard(radius: 22)
                    }
                    .buttonStyle(.plain)
                }

                Text("ABONOS").font(.kuki(12, .heavy)).foregroundStyle(K.muted).padding(.leading, 4)
                if abonos.isEmpty {
                    Text("Todavía no hay abonos. Cada abono baja «Te quedan» porque esa plata ya está apartada.")
                        .font(.kuki(14, .medium)).foregroundStyle(K.muted)
                } else {
                    MovementList(items: abonos)
                }

                HStack {
                    Button("Editar") { editing = GoalDraft(goal) }.font(.kuki(15, .bold)).foregroundStyle(K.ink)
                    Spacer()
                    Button("Eliminar meta") { confirmDelete = true }.font(.kuki(15, .bold)).foregroundStyle(K.coral)
                }
                .padding(.top, 6)
            }
            .padding(20)
        }
        .background(K.bg)
        .overlay(alignment: .bottom) { UndoToastView().padding(.bottom, 12) }
        .sheet(item: $contributing) { ContributeSheet(contribution: $0).presentationDetents([.large]) }
        .sheet(item: $editing) { GoalEditor(draft: $0) }
        .sheet(isPresented: $simulating) { PrepaymentView(goal: goal) }
        .sheet(isPresented: $updatingBalance) { BalanceSheet(goal: goal).presentationDetents([.medium]) }
        .kukiConfirm(isPresented: $confirmDelete, icon: "trash.fill", title: "¿Eliminar «\(goal.name)»?",
                     message: "Los abonos que hiciste se quedan en tus movimientos.", confirm: "Eliminar", height: 330) {
            context.delete(goal)
            try? context.save()
            dismiss()
        }
    }
}

// MARK: - Ciclo de la tarjeta

/// Tarjeta de crédito: el ciclo (corte → pago), cuánto pagar y cuándo, consejos según sus datos y las próximas cuotas.
struct CardCycle: View {
    let goal: Goal
    let movements: [Movement]
    private let cal = Calendar.current

    private func short(_ d: Date) -> String { d.formatted(.dateTime.day().month(.wide)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("TU TARJETA").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
            if goal.cutoffDay == 0 || goal.paymentDay == 0 {
                tip("calendar.badge.exclamationmark", "Completa los datos de la tarjeta",
                    "Pon el día de corte y de pago en Ajustes › Medios de pago y Kuki te dice cuándo y cuánto pagar.")
            }
            if let cut = goal.nextCutoff(), let pay = goal.dueDate(forPurchase: cut) {
                tip("scissors", "Corte el \(short(cut))", "Lo que compres hasta ese día lo pagas el \(short(pay)).")
                let buy = cal.date(byAdding: .day, value: 1, to: cut)!
                if let late = goal.dueDate(forPurchase: buy), let days = cal.dateComponents([.day], from: buy, to: late).day {
                    tip("cart.fill", "Compras grandes: desde el \(short(buy))", "Justo después del corte tienes \(days) días para pagarlas.")
                }
            }
            if let due = goal.nextPayment() {
                let amount = goal.payment(movements, due: due)
                tip("checkmark.seal.fill", amount > 0 ? "Paga \(amount.money) antes del \(short(due))" : "Pago el \(short(due))",
                    "Paga completas las compras a 1 cuota: así no te cobran intereses por ellas. Pagar solo el mínimo sale caro.")
            }
            if goal.interestRate > 0 {
                let cost = goal.installment(of: 1_000_000, in: 24) * 24
                tip("percent", "Diferir a cuotas cuesta", "Con tu tasa (\(goal.interestRate.formatted(.number.precision(.fractionLength(0...1))))% E.A.), \(1_000_000.money) a 24 cuotas te sale en \(cost.money). Si puedes, a 1 cuota.")
            }
            if goal.creditLimit > 0 {
                let used = max(0, goal.target - goal.progress(movements))
                let pct = Int((Double(used) / Double(goal.creditLimit) * 100).rounded())
                tip("gauge.with.needle.fill", "Usas el \(pct)% de tu cupo",
                    pct > 30 ? "Lo ideal es usar menos del 30%: cuida tu historial en las centrales de riesgo." : "Vas bien: menos del 30% cuida tu historial.")
            }
            if goal.cardFee > 0 {
                tip("banknote.fill", "Cuota de manejo: \(goal.cardFee.money) al mes", "Son \((goal.cardFee * 12).money) al año. Pregúntale al banco si te la quitan.")
            }
            if let first = goal.nextPayment() {
                Text("PRÓXIMOS PAGOS").font(.kuki(12, .heavy)).foregroundStyle(K.muted).padding(.top, 4)
                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { i in
                        let due = cal.date(byAdding: .month, value: i, to: first)!
                        if i > 0 { RowDivider() }
                        HStack {
                            Text(short(due)).font(.kuki(15, .bold)).foregroundStyle(K.ink)
                            Spacer()
                            Text(goal.payment(movements, due: due).money).font(.kuki(15, .heavy)).foregroundStyle(K.inkDeep)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    }
                }
                .kukiCard()
            }
        }
    }

    private func tip(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(K.inkDeep)
                .frame(width: 34, height: 34).background(goal.color, in: .rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.kuki(15, .bold)).foregroundStyle(K.ink)
                Text(detail).font(.kuki(13, .medium)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Actualizar saldo (tarjeta)

/// La tarjeta cambia con compras que no pasan por Kuki: se iguala con el saldo que muestra el banco.
struct BalanceSheet: View {
    let goal: Goal
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var movements: [Movement]
    @State private var balance = 0
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(title: "Actualizar saldo")
            Text("¿Cuánto debes hoy en \(goal.name)? Míralo en la app del banco o en el extracto.")
                .font(.kuki(15, .semibold)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Text(Currency.current.symbol).font(.kuki(34, .black))
                MoneyField(value: $balance)
                    .keyboardType(.numberPad)
                    .focused($focused)
                    .font(.kuki(34, .black))
            }
            .foregroundStyle(K.ink)
            .padding(16)
            .kukiCard(radius: 22)
            Text("En Kuki llevabas \(max(0, goal.target - goal.progress(movements)).money). No cambia lo que has gastado este mes.")
                .font(.kuki(13, .medium)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Guardar saldo") {
                let previous = goal.target
                let context = context
                goal.setBalance(balance, movements)
                try? context.save()
                Store.didChange()
                UndoToast.shared.show("Saldo de \(goal.name) actualizado") {
                    goal.target = previous
                    try? context.save()
                    Store.didChange()
                }
                dismiss()
            }
            .buttonStyle(PrimaryButton())
        }
        .padding(20)
        .background(K.bg)
        .onAppear {
            balance = max(0, goal.target - goal.progress(movements))
            focused = true
        }
    }
}

// MARK: - Abonar

struct Contribution: Identifiable {
    let goal: Goal
    let suggested: Int?
    var id: String { goal.uid }
}

struct ContributeSheet: View {
    let contribution: Contribution
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var movements: [Movement]
    @State private var amount = 0
    @FocusState private var focused: Bool

    var body: some View {
        let g = contribution.goal
        let done = g.progress(movements)
        let remaining = max(0, g.target - done)
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(title: "Abonar")
            HStack(spacing: 12) {
                Image(systemName: g.symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(K.inkDeep)
                    .frame(width: 44, height: 44).background(g.color, in: .rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(g.name).font(.kuki(16, .heavy)).foregroundStyle(K.ink).lineLimit(1)
                        Spacer()
                        Text("Faltan \(remaining.money)").font(.kuki(13, .bold)).foregroundStyle(K.muted)
                    }
                    KukiProgress(value: g.target > 0 ? min(1, Double(done + amount) / Double(g.target)) : 0)
                        .animation(.snappy, value: amount)
                }
            }

            HStack(spacing: 6) {
                Text(Currency.current.symbol).font(.kuki(34, .black))
                MoneyField(value: $amount)
                    .keyboardType(.numberPad)
                    .focused($focused)
                    .font(.kuki(34, .black))
            }
            .foregroundStyle(K.ink)
            .padding(16)
            .kukiCard(radius: 22)

            let options = quickAmounts(remaining: remaining)
            if let suggested = contribution.suggested.map({ min($0, remaining) }), suggested > 0 {
                quickCard(title: "Lo que sugiere Kuki", value: suggested, note: "Lo que te puede sobrar este mes", wide: true)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(options, id: \.1) { label, value in quickCard(title: label, value: value, note: nil, wide: false) }
            }

            if amount > 0 { impact(g, remaining: remaining) }

            Spacer(minLength: 0)
            Button("Abonar \(amount > 0 ? amount.money : "")") { save(remaining: remaining) }
                .buttonStyle(PrimaryButton())
                .disabled(amount <= 0)
                .opacity(amount <= 0 ? 0.4 : 1)
        }
        .padding(20)
        .background(K.bg)
        .onAppear { amount = min(contribution.suggested ?? 0, remaining) }
        .sensoryFeedback(.selection, trigger: amount)
    }

    private func quickCard(title: String, value: Int, note: String?, wide: Bool) -> some View {
        let on = amount == value
        return Button { amount = value; focused = false } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.kuki(13, .bold)).foregroundStyle(on ? K.inkDeep.opacity(0.75) : K.muted)
                    Text(value.money).font(.kuki(wide ? 20 : 17, .heavy)).foregroundStyle(on ? K.inkDeep : K.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if let note { Text(note).font(.kuki(12, .medium)).foregroundStyle(on ? K.inkDeep.opacity(0.7) : K.muted) }
                }
                Spacer(minLength: 0)
                if wide { Image(systemName: on ? "checkmark.circle.fill" : "sparkles").font(.system(size: 20, weight: .bold)).foregroundStyle(K.inkDeep) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(on ? K.mint : K.card, in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(on ? .clear : K.line, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    /// Qué logra el abono: cuánto falta después y, en deudas con cuota, cuánto antes terminas.
    private func impact(_ g: Goal, remaining: Int) -> some View {
        let after = max(0, remaining - amount)
        var lines = [after == 0 ? (g.kind == .debt ? "¡Con esto la terminas de pagar! 🎉" : "¡Con esto logras tu meta! 🎉")
                                : "Después de este abono te faltan \(after.money)."]
        if g.kind == .debt, after > 0, g.payment(movements) > 0,
           let r = DebtEngine.prepayment(balance: remaining, ea: g.interestRate, payment: g.payment(movements), extra: amount), r.monthsGained > 0 {
            lines.append("Terminas \(r.monthsGained) \(r.monthsGained == 1 ? "mes" : "meses") antes y te ahorras \(r.termSavings.money) en intereses (si eliges reducir plazo).")
        }
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(lines, id: \.self) { Text($0).font(.kuki(14, .semibold)).foregroundStyle(K.inkDeep).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.mintSoft.opacity(0.6), in: .rect(cornerRadius: 18))
        .animation(.snappy, value: amount)
    }

    private func quickAmounts(remaining: Int) -> [(String, Int)] {
        var out: [(String, Int)] = []
        let suggested = contribution.suggested.map { min($0, remaining) } ?? 0
        let cuota = contribution.goal.payment(movements)
        if cuota > 0, cuota < remaining, cuota != suggested { out.append(("Una cuota", cuota)) }
        for v in [50_000, 100_000, 200_000, 500_000] where v < remaining && v != suggested && v != cuota && out.count < 3 { out.append(("Abonar", v)) }
        if remaining > 0, remaining != suggested { out.append(("Todo lo que falta", remaining)) }
        return out
    }

    private func save(remaining: Int) {
        let g = contribution.goal
        // El abono sale de tu plata, salvo la parte que paga compras ya anotadas con esa tarjeta (esas ya contaron al comprar)
        let covered = g.type == .card ? min(amount, g.unpaidCharges(movements)) : 0
        let parts = [(amount - covered, false), (covered, true)].filter { $0.0 > 0 }
        let added = parts.map { value, transfer in
            let m = Movement(title: "Abono · \(g.name)", category: .goals, amount: -value, source: "goal")
            m.goalID = g.uid // el abono queda enlazado a la meta
            m.isTransfer = transfer
            return m
        }
        let context = context
        added.forEach(context.insert)
        try? context.save()
        Store.didChange(recordedToday: true)
        dismiss()
        UndoToast.shared.show("Abonaste \(amount.money) a \(g.name) \(Pet.current.emoji)") {
            added.forEach(context.delete)
            try? context.save()
            Store.didChange()
        }
    }
}

// MARK: - Crear / editar

struct GoalDraft: Identifiable {
    var id = UUID()
    var goal: Goal?
    var kind: Goal.Kind = .saving
    var name = ""
    var icon = "target"
    var hex = 0x8BE5B6
    var target = 0
    var initial = 0
    var monthlyPayment = 0
    var interestRate = 0.0
    var debtType: Goal.DebtType?
    var paymentDay = 0
    var hasDeadline = false
    var deadline = Calendar.current.date(byAdding: .month, value: 6, to: .now)!

    init() {}
    init(kind: Goal.Kind, name: String, icon: String, hex: Int) { self.kind = kind; self.name = name; self.icon = icon; self.hex = hex }
    init(_ g: Goal) {
        goal = g; kind = g.kind; name = g.name; icon = g.symbol; hex = g.hex != 0 ? g.hex : (g.kind == .debt ? 0xFFB8A3 : 0x8BE5B6); target = g.target; initial = g.initial
        monthlyPayment = g.monthlyPayment; interestRate = g.interestRate; debtType = g.type; paymentDay = g.paymentDay
        hasDeadline = g.deadline != nil; deadline = g.deadline ?? deadline
    }
}

struct GoalEditor: View {
    @State var draft: GoalDraft
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: draft.goal == nil ? (draft.kind == .debt ? "Nueva deuda" : "Nueva meta") : (draft.kind == .debt ? "Editar deuda" : "Editar meta"))

                kindSwitch

                if draft.kind == .debt { debtTypePicker }

                field("Nombre") {
                    HStack(spacing: 10) {
                        TextField(draft.kind == .debt ? (draft.debtType == .card ? "Ej. Visa Bancolombia" : "Ej. Crédito Davivienda") : "Ej. Viaje a Cartagena", text: $draft.name)
                            .font(.kuki(17, .semibold))
                        IconButton(icon: $draft.icon, hex: $draft.hex, symbols: Goal.symbols)
                    }
                    .padding(.vertical, -6)
                }

                field(draft.kind == .debt ? "Cuánto debes hoy" : "Cuánto quieres juntar") { money($draft.target) }
                field(draft.kind == .debt ? "Ya pagado (opcional)" : "Ya tienes ahorrado (opcional)") { money($draft.initial) }

                if draft.kind == .debt {
                    field(draft.debtType == .card ? "Cuota del saldo que ya traes (opcional)" : "Cuota mensual") { money($draft.monthlyPayment) }
                    if draft.debtType == .card {
                        Text("Las compras que anotes con esta tarjeta a cuotas se suman solas a la cuota de cada mes.")
                            .font(.kuki(13, .medium)).foregroundStyle(K.muted)
                    }
                    field("Día de pago") {
                        Picker("Día de pago", selection: $draft.paymentDay) {
                            Text("No sé").tag(0)
                            ForEach(1...31, id: \.self) { Text("Día \($0)").tag($0) }
                        }
                        .tint(K.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    field("Tasa de interés efectiva anual % (opcional)") {
                        TextField("Ej. 28", value: $draft.interestRate.orEmpty, format: .number)
                            .keyboardType(.decimalPad)
                            .font(.kuki(17, .semibold))
                    }
                    Text("La tasa E.A. aparece en el extracto o en la app del banco, junto al saldo. Con ella Kuki sabe qué deuda te cuesta más.")
                        .font(.kuki(12, .medium)).foregroundStyle(K.muted)
                } else {
                    Toggle("Tengo una fecha", isOn: $draft.hasDeadline.animation()).font(.kuki(16, .bold)).tint(K.mint)
                    if draft.hasDeadline {
                        DatePicker("Fecha", selection: $draft.deadline, in: Date.now..., displayedComponents: .date)
                            .font(.kuki(16, .semibold))
                    }
                }

                Button(draft.goal == nil ? (draft.kind == .debt ? "Crear deuda" : "Crear meta") : "Guardar") { save() }
                    .buttonStyle(PrimaryButton())
                    .disabled(!valid)
                    .opacity(valid ? 1 : 0.4)
                    .padding(.top, 6)
            }
            .foregroundStyle(K.ink)
            .padding(20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(K.bg)
    }

    /// Ahorro / Deuda con el estilo de Kuki (como Gasto / Ingreso en "Nuevo gasto").
    private var kindSwitch: some View {
        KukiSwitch(selection: $draft.kind, options: [(.saving, "Ahorro", "target"), (.debt, "Deuda", "creditcard.fill")]) { k in
            // Ícono y color por defecto del tipo, si no los ha cambiado
            if k == .debt, draft.icon == "target" { draft.icon = "creditcard.fill"; draft.hex = 0xFFB8A3 }
            if k == .saving, draft.icon == "creditcard.fill" { draft.icon = "target"; draft.hex = 0x8BE5B6 }
        }
    }

    /// Una deuda necesita su cuota: sin ella no hay plan de pago ni avisos.
    private var valid: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && draft.target > 0 && (draft.kind == .saving || draft.monthlyPayment > 0 || draft.debtType == .card) // la tarjeta suma la cuota de sus compras
    }

    private var debtTypePicker: some View {
        ScrollViewReader { proxy in
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Goal.DebtType.allCases) { t in
                    let on = draft.debtType == t
                    Button {
                        draft.debtType = t
                        draft.icon = t.icon
                        draft.hex = t.hex
                    } label: {
                        Label(t.name, systemImage: t.icon)
                            .font(.kuki(14, .bold))
                            .foregroundStyle(on ? K.onButton : K.ink)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(on ? K.button : K.card, in: .capsule)
                            .overlay(Capsule().stroke(on ? K.button : K.line, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .id(t)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 2)
        }
        .onAppear { if let t = draft.debtType { proxy.scrollTo(t, anchor: .center) } }
        }
        .padding(.horizontal, -20)
    }

    private func field<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.kuki(13, .heavy)).foregroundStyle(K.muted)
            content().padding(14).kukiCard(radius: 18)
        }
    }

    private func money(_ value: Binding<Int>) -> some View {
        HStack(spacing: 4) {
            Text(Currency.current.symbol).font(.kuki(17, .bold))
            MoneyField(value: value)
                .keyboardType(.numberPad)
                .font(.kuki(17, .semibold))
        }
    }

    private func save() {
        let name = String(draft.name.trimmingCharacters(in: .whitespaces).prefix(40))
        let g = draft.goal ?? Goal(kind: draft.kind, name: name, emoji: "🎯", target: draft.target)
        g.kind = draft.kind
        g.name = name
        g.icon = draft.icon
        g.hex = draft.hex
        g.target = draft.target
        g.initial = draft.initial
        g.monthlyPayment = draft.kind == .debt ? draft.monthlyPayment : 0
        g.interestRate = draft.kind == .debt ? draft.interestRate : 0
        g.debtType = draft.kind == .debt ? (draft.debtType?.rawValue ?? "") : ""
        g.paymentDay = draft.kind == .debt ? draft.paymentDay : 0
        g.deadline = draft.kind == .saving && draft.hasDeadline ? draft.deadline : nil
        if draft.goal == nil { context.insert(g) }
        try? context.save()
        Reminder.scheduleCharges()
        dismiss()
    }
}

extension Planner {
    /// Sugerencias de este mes: lo que entró menos lo que se proyecta gastar (con fijos y cuotas pendientes).
    static func thisMonth(movements: [Movement], goals: [Goal], fixed: [FixedExpense]) -> Plan {
        let income = Stats.month(movements).income
        let surplus = income - Insights.projectedSpend(movements, fixedToPay: FixedExpense.stillToPay(fixed, movements) + Goal.stillToPay(goals, movements))
        let states = goals.map { g in
            GoalState(id: g.uid, name: g.name, kind: g.kind, remaining: max(0, g.target - g.progress(movements)),
                      monthlyPayment: g.monthlyPayment, interestRate: g.interestRate, deadline: g.deadline)
        }
        return plan(goals: states, surplus: surplus)
    }
}

// MARK: - Selector de ícono y color (se abre encima, desde el ícono)

struct IconColorPicker: View {
    @Binding var icon: String
    @Binding var hex: Int
    let symbols: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                FixedGlyph(icon: icon, size: 20)
                    .frame(width: 48, height: 48).background(Color(hex: UInt(hex)), in: .rect(cornerRadius: 15))
                Text("Ícono y color").font(.kuki(17, .heavy)).foregroundStyle(K.ink)
                Spacer()
                Button("Listo") { dismiss() }.font(.kuki(15, .bold)).foregroundStyle(K.ink)
            }
            HStack(spacing: 6) {
                ForEach(CustomCategory.palette, id: \.self) { h in
                    Button { hex = Int(h) } label: {
                        Circle().fill(Color(hex: h)).frame(width: 26, height: 26)
                            .overlay(Circle().stroke(K.ink, lineWidth: hex == Int(h) ? 2.5 : 0).padding(-3))
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Color")
                    .accessibilityAddTraits(hex == Int(h) ? .isSelected : [])
                }
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) {
                    ForEach(symbols, id: \.self) { sym in
                        Button { icon = sym } label: {
                            FixedGlyph(icon: sym, size: 16, onColor: icon == sym)
                                .frame(width: 38, height: 38)
                                .background(icon == sym ? Color(hex: UInt(hex)) : K.bg, in: .rect(cornerRadius: 11))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 330, height: 400)
        .background(K.card)
        .sensoryFeedback(.selection, trigger: icon)
        .sensoryFeedback(.selection, trigger: hex)
    }
}

/// Ícono que se toca para cambiarlo: abre el selector de ícono y color encima.
struct IconButton: View {
    @Binding var icon: String
    @Binding var hex: Int
    let symbols: [String]
    var size: CGFloat = 42
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            FixedGlyph(icon: icon, size: size * 0.4)
                .frame(width: size, height: size)
                .background(Color(hex: UInt(hex)), in: .rect(cornerRadius: size * 0.31))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "pencil").font(.system(size: 9, weight: .heavy)).foregroundStyle(K.onButton)
                        .frame(width: 18, height: 18).background(K.button, in: .circle)
                        .offset(x: 4, y: 4)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Cambiar ícono y color")
        .popover(isPresented: $open, arrowEdge: .top) {
            IconColorPicker(icon: $icon, hex: $hex, symbols: symbols)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// Selector de dos o tres opciones con el estilo de Kuki (cápsula verde oscuro que se desliza).
struct KukiSwitch<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String, icon: String?)]
    var onChange: (Value) -> Void = { _ in }
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { o in
                Button {
                    withAnimation(.spring(duration: 0.3)) { selection = o.value; onChange(o.value) }
                } label: {
                    Group {
                        if let icon = o.icon { Label(o.title, systemImage: icon) } else { Text(o.title) }
                    }
                    .font(.kuki(15))
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .contentShape(.capsule)
                    .foregroundStyle(selection == o.value ? K.onButton : K.ink)
                    .background {
                        if selection == o.value { Capsule().fill(K.button).matchedGeometryEffect(id: "pill", in: ns) }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == o.value ? .isSelected : [])
            }
        }
        .padding(5)
        .kukiCard(radius: 30)
    }
}
