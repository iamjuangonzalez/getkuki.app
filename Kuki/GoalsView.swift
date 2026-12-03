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
    #if DEBUG
    @State private var showDebtPlan = Demo.on && Demo.openDebtPlan
    #else
    @State private var showDebtPlan = false
    #endif
    @AppStorage("isPro", store: Store.defaults) private var isPro = false

    /// Plan gratis: hasta 2 metas. PRO: ilimitadas.
    private var canAdd: Bool { isPro || goals.count < Pro.freeGoals }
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
                } else {
                    section("Deudas", goals.filter { $0.kind == .debt })
                    if goals.contains(where: { $0.kind == .debt }) { debtPlanButton }
                    section("Ahorros", goals.filter { $0.kind == .saving })
                    if !isPro { freeLimitNote }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(K.bg)
        .sheet(item: $editing) { GoalEditor(draft: $0) }
        .sheet(item: $contributing) { ContributeSheet(contribution: $0).presentationDetents([.medium]) }
        .sheet(item: $detail) { GoalDetail(goal: $0) }
        .sheet(isPresented: $showPro) { ProView() }
        .sheet(isPresented: $showDebtPlan) { DebtPlanView(suggestedExtra: plan.suggestions.first.map { _ in plan.available } ?? 0) }
    }

    private var debtPlanButton: some View {
        Button { showDebtPlan = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "chart.line.downtrend.xyaxis").font(.system(size: 16, weight: .bold)).foregroundStyle(K.inkDeep)
                    .frame(width: 40, height: 40).background(K.yellow, in: .rect(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Plan de pago").font(.kuki(16, .heavy)).foregroundStyle(K.ink)
                    Text("Cuándo sales de deudas y a cuál abonar primero").font(.kuki(13, .medium)).foregroundStyle(K.muted)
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
                     ? "Plan gratis: \(goals.count) de \(Pro.freeGoals) metas. Con PRO son ilimitadas."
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
                            Text(o.1).font(.kuki(15, .bold)).foregroundStyle(K.ink).lineLimit(2)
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
        let pct = goal.target > 0 ? min(1, Double(progress) / Double(goal.target)) : 0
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
                Text(goal.kind == .debt ? "Pagado \(progress.money)" : "Llevas \(progress.money)")
                Spacer()
                Text(goal.kind == .debt ? "de \(goal.target.money)" : "meta \(goal.target.money)")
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

    var body: some View {
        let abonos = movements.filter { $0.goalID == goal.uid }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: goal.name)
                GoalCard(goal: goal, progress: goal.progress(movements))
                Button(goal.kind == .debt ? "Abonar a la deuda" : "Abonar a la meta") {
                    contributing = Contribution(goal: goal, suggested: goal.monthlyPayment > 0 ? goal.monthlyPayment : nil)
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
        .sheet(item: $contributing) { ContributeSheet(contribution: $0).presentationDetents([.medium]) }
        .sheet(item: $editing) { GoalEditor(draft: $0) }
        .sheet(isPresented: $simulating) { PrepaymentView(goal: goal) }
        .confirmationDialog("¿Eliminar «\(goal.name)»?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                context.delete(goal)
                try? context.save()
                dismiss()
            }
        } message: {
            Text("Los abonos que hiciste se quedan en tus movimientos.")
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
        let remaining = max(0, g.target - g.progress(movements))
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(title: "Abonar")
            Text("\(g.name) · faltan \(remaining.money)").font(.kuki(15, .semibold)).foregroundStyle(K.muted)
            HStack(spacing: 6) {
                Text(Currency.current.symbol).font(.kuki(34, .black))
                TextField("0", value: $amount, format: .number.locale(Currency.current.locale))
                    .keyboardType(.numberPad)
                    .focused($focused)
                    .font(.kuki(34, .black))
            }
            .foregroundStyle(K.ink)
            .padding(16)
            .kukiCard(radius: 22)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickAmounts(remaining: remaining), id: \.1) { label, value in
                        Button { amount = value } label: {
                            Text(label).font(.kuki(14, .bold)).foregroundStyle(K.ink)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(amount == value ? K.mintSoft : K.card, in: .capsule)
                                .overlay(Capsule().stroke(K.line, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Spacer(minLength: 0)
            Button("Abonar \(amount > 0 ? amount.money : "")") { save(remaining: remaining) }
                .buttonStyle(PrimaryButton())
                .disabled(amount <= 0)
                .opacity(amount <= 0 ? 0.4 : 1)
        }
        .padding(20)
        .background(K.bg)
        .onAppear { amount = min(contribution.suggested ?? 0, remaining) }
    }

    private func quickAmounts(remaining: Int) -> [(String, Int)] {
        var out: [(String, Int)] = []
        if let s = contribution.suggested, s > 0 { out.append(("Sugerido \(min(s, remaining).money)", min(s, remaining))) }
        for v in [50_000, 100_000, 200_000] where v < remaining { out.append((v.money, v)) }
        if remaining > 0 { out.append(("Todo \(remaining.money)", remaining)) }
        return out
    }

    private func save(remaining: Int) {
        let g = contribution.goal
        let m = Movement(title: "Abono · \(g.name)", category: .goals, amount: -amount, source: "goal")
        m.goalID = g.uid // el abono queda enlazado a la meta
        context.insert(m)
        try? context.save()
        Store.didChange(recordedToday: true)
        dismiss()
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

                Picker("Tipo", selection: $draft.kind) {
                    Text("Ahorro").tag(Goal.Kind.saving)
                    Text("Deuda").tag(Goal.Kind.debt)
                }
                .pickerStyle(.segmented)

                if draft.kind == .debt { debtTypePicker }

                field("Nombre") {
                    TextField(draft.kind == .debt ? (draft.debtType == .card ? "Ej. Visa Bancolombia" : "Ej. Crédito Davivienda") : "Ej. Viaje a Cartagena", text: $draft.name)
                        .font(.kuki(17, .semibold))
                }

                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        Image(systemName: draft.icon).font(.system(size: 22, weight: .bold)).foregroundStyle(K.inkDeep)
                            .frame(width: 52, height: 52).background(Color(hex: UInt(draft.hex)), in: .rect(cornerRadius: 16))
                        HStack {
                            ForEach(CustomCategory.palette, id: \.self) { h in
                                Button { draft.hex = Int(h) } label: {
                                    Circle().fill(Color(hex: h)).frame(width: 24, height: 24)
                                        .overlay(Circle().stroke(K.ink, lineWidth: draft.hex == Int(h) ? 2.5 : 0).padding(-3))
                                }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity)
                                .accessibilityLabel("Color")
                                .accessibilityAddTraits(draft.hex == Int(h) ? .isSelected : [])
                            }
                        }
                    }
                    RowDivider().padding(.leading, -64)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 8) {
                        ForEach(Goal.symbols, id: \.self) { sym in
                            Button { draft.icon = sym } label: {
                                Image(systemName: sym).font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(draft.icon == sym ? K.inkDeep : K.ink)
                                    .frame(width: 36, height: 36)
                                    .background(draft.icon == sym ? Color(hex: UInt(draft.hex)) : .clear, in: .rect(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
                .kukiCard(radius: 20)

                field(draft.kind == .debt ? "Cuánto debes hoy" : "Cuánto quieres juntar") { money($draft.target) }
                field(draft.kind == .debt ? "Ya pagado (opcional)" : "Ya tienes ahorrado (opcional)") { money($draft.initial) }

                if draft.kind == .debt {
                    field("Cuota mensual") { money($draft.monthlyPayment) }
                    field("Día de pago") {
                        Picker("Día de pago", selection: $draft.paymentDay) {
                            Text("No sé").tag(0)
                            ForEach(1...31, id: \.self) { Text("Día \($0)").tag($0) }
                        }
                        .tint(K.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    field("Tasa de interés efectiva anual % (opcional)") {
                        TextField("Ej. 28", value: $draft.interestRate, format: .number)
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

                Button(draft.goal == nil ? "Crear meta" : "Guardar") { save() }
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

    /// Una deuda necesita su cuota: sin ella no hay plan de pago ni avisos.
    private var valid: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && draft.target > 0 && (draft.kind == .saving || draft.monthlyPayment > 0)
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
            TextField("0", value: value, format: .number.locale(Currency.current.locale))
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
