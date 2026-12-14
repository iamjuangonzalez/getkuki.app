import SwiftUI
import SwiftData

struct HomeView: View {
    #if DEBUG
    @State private var showAll = Demo.on && Demo.openAll
    @State private var showStats = Demo.on && Demo.openStats
    #else
    @State private var showAll = false
    @State private var showStats = false
    #endif
    @Namespace private var zoom
    // ponytail: carga todos los movimientos; filtrar por mes en la consulta cuando haya miles
    @Query(sort: \Movement.date, order: .reverse) private var movements: [Movement]
    @Query private var fixed: [FixedExpense]
    @Query private var goals: [Goal]
    @State private var editingFixed: FixedDraft?
    @State private var contributing: Contribution?
    @State private var goalDetail: Goal?
    @State private var editingGoal: GoalDraft?
    @State private var showDebtPlan = false
    @AppStorage("isPro", store: Store.defaults) private var isPro = false
    @AppStorage("planCardHidden", store: Store.defaults) private var planCardHidden = false
    #if DEBUG
    @State private var showDiagnosis = Demo.on && Demo.openDiagnosis
    #else
    @State private var showDiagnosis = false
    #endif
    @State private var showFixed = false
    @Environment(\.modelContext) private var context

    private var left: Int { Stats.month(movements).left }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                hero
                planCard
                cuotasQuestions
                upcoming
                OwedCard()
                if !movements.isEmpty || !goals.isEmpty {
                    Button { showDiagnosis = true } label: {
                        DiagnosisRow(result: Diagnosis.evaluate(movements: movements, goals: goals, fixed: fixed))
                    }
                    .buttonStyle(.plain)
                }
                recent
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120) // espacio para la barra de pestañas
        }
        .background(K.bg)
        .fullScreenCover(isPresented: $showStats) {
            AnalyticsView().zoomTransition(from: "stats", in: zoom)
        }
        .sheet(isPresented: $showAll) {
            MovementsView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingFixed) { FixedEditor(draft: $0) }
        .sheet(isPresented: $showFixed, onDismiss: { if Tour.shared.step == .fixed { Tour.shared.finish() } }) { FixedExpensesView() }
        .onChange(of: Tour.shared.step) { if Tour.shared.step == .fixed { showFixed = true } }
        .sheet(item: $contributing) { ContributeSheet(contribution: $0).presentationDetents([.large]) }
        .sheet(item: $goalDetail) { GoalDetail(goal: $0) }
        .sheet(isPresented: $showDiagnosis) { DiagnosisView() }
        .sheet(item: $editingGoal) { GoalEditor(draft: $0) }
        .sheet(isPresented: $showDebtPlan) { DebtPlanView(suggestedExtra: Planner.thisMonth(movements: movements, goals: goals, fixed: fixed).available) }
        .onChange(of: fixed.map { "\($0.uid)\($0.name)\($0.amount)\($0.cycle)\($0.day)\($0.month)" }, initial: true) {
            Reminder.scheduleCharges()
        }
        .sensoryFeedback(.success, trigger: movements.count)
    }

    /// Cobros y cuotas sin pagar ("¿Ya se pagó?") y los de los próximos 7 días. Si no hay nada, no ocupa espacio.
    @ViewBuilder private var upcoming: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let pending = fixed.compactMap { f in f.pendingDue(movements).map { (f: f, due: $0) } }.sorted { $0.due < $1.due }
        let debtsDue = goals.compactMap { g in g.unpaidRecentDue(movements).map { (g: g, due: $0) } }.sorted { $0.due < $1.due }
        let soon = upcomingItems(today: today, cal: cal)
        if !pending.isEmpty || !debtsDue.isEmpty || !soon.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Próximos cobros").font(.kuki(17, .heavy)).foregroundStyle(K.ink)
                    Spacer()
                    Button("Ver todos") { showFixed = true }.font(.kuki(14, .bold)).foregroundStyle(K.muted)
                }
                ForEach(debtsDue.prefix(2), id: \.g.uid) { item in debtQuestion(item.g, due: item.due) }
                ForEach(pending.prefix(2), id: \.f.uid) { item in paidQuestion(item.f, due: item.due) }
                if !soon.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(soon, id: \.id) { item in
                                Button(action: item.open) {
                                    upcomingChip(icon: item.icon, color: item.color, name: item.name, days: item.days, amount: item.amount)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 2)
                    }
                    .padding(.horizontal, -20)
                }
            }
            .animation(.snappy, value: pending.count + debtsDue.count)
        }
    }

    /// Gastos fijos y cuotas de deudas de los próximos 7 días que aún no se han pagado, del más cercano al más lejano.
    private func upcomingItems(today: Date, cal: Calendar) -> [(id: String, icon: String, color: Color, name: String, days: Int, amount: Int, open: () -> Void)] {
        let days = { (d: Date) in cal.dateComponents([.day], from: today, to: d).day ?? 99 }
        let fixedSoon = fixed.compactMap { f -> (id: String, icon: String, color: Color, name: String, days: Int, amount: Int, open: () -> Void)? in
            let due = f.nextDue()
            guard (1...7).contains(days(due)), !f.isLogged(due, movements) else { return nil }
            return (f.uid, f.icon, f.color, f.name, days(due), f.amount, { editingFixed = FixedDraft(f) })
        }
        let debtSoon = goals.compactMap { g -> (id: String, icon: String, color: Color, name: String, days: Int, amount: Int, open: () -> Void)? in
            guard g.target > g.progress(movements), let due = g.nextPayment(), g.payment(movements, due: due) > 0,
                  (1...7).contains(days(due)), !g.isPaid(due: due, movements) else { return nil }
            return (g.uid, g.symbol, g.color, "Cuota \(g.name)", days(due), min(g.payment(movements, due: due), g.target - g.progress(movements)),
                    { contributing = Contribution(goal: g, suggested: g.payment(movements, due: due)) })
        }
        return (fixedSoon + debtSoon).sorted { $0.days < $1.days }
    }

    /// Compras con tarjeta que llegaron por Apple Pay: el banco no dice a cuántas cuotas fueron.
    @ViewBuilder private var cuotasQuestions: some View {
        let unknown = movements.filter { $0.installments == 0 && !$0.chargedDebtID.isEmpty }
        if !unknown.isEmpty {
            VStack(spacing: 10) {
                ForEach(unknown.prefix(3)) { m in cuotasQuestion(m) }
            }
            .animation(.snappy, value: unknown.count)
        }
    }

    private func cuotasQuestion(_ m: Movement) -> some View {
        let card = goals.first { $0.uid == m.chargedDebtID }
        let set = { (n: Int) in
            let context = context
            withAnimation(.snappy) { m.installments = n }
            try? context.save()
            Store.didChange()
            UndoToast.shared.show(n == 1 ? "Anotada a 1 cuota" : "Anotada a \(n) cuotas") {
                withAnimation(.snappy) { m.installments = 0 }
                try? context.save()
                Store.didChange()
            }
        }
        return HStack(spacing: 12) {
            Image(systemName: "creditcard").font(.system(size: 15, weight: .bold)).foregroundStyle(K.inkDeep)
                .frame(width: 38, height: 38).background(card?.color ?? K.mintSoft, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 1) {
                Text("¿A cuántas cuotas?").font(.kuki(15, .heavy)).foregroundStyle(K.ink).lineLimit(1)
                Text("\(m.title) · \((-m.amount).money)").font(.kuki(13, .semibold)).foregroundStyle(K.muted)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            Menu {
                ForEach([2, 3, 6, 12, 24, 36], id: \.self) { n in Button("\(n) cuotas") { set(n) } }
            } label: {
                Text("Más").font(.kuki(14, .bold)).foregroundStyle(K.ink).lineLimit(1).fixedSize()
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(K.line, in: .capsule)
            }
            .accessibilityLabel("Elegir más cuotas")
            Button { set(1) } label: {
                Text("1").font(.kuki(14, .bold)).foregroundStyle(K.onButton)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(K.button, in: .capsule)
            }
            .accessibilityLabel("A una cuota")
        }
        .buttonStyle(.plain)
        .padding(12)
        .kukiCard(radius: 20)
    }

    /// Sí: abre Abonar con la cuota (la persona confirma el monto). Todavía no: deja de preguntar por esa cuota.
    private func debtQuestion(_ g: Goal, due: Date) -> some View {
        let cal = Calendar.current
        let when = cal.isDateInToday(due) ? "se paga hoy" : cal.isDateInYesterday(due) ? "tocaba ayer"
            : "tocaba el " + due.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_CO")))
        return HStack(spacing: 12) {
            // Tocar el nombre abre el detalle de la deuda
            Button { goalDetail = g } label: {
                HStack(spacing: 12) {
                    Image(systemName: g.symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(K.inkDeep)
                        .frame(width: 38, height: 38).background(g.color, in: .rect(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("¿Ya pagaste la cuota de \(g.name)?").font(.kuki(15, .heavy)).foregroundStyle(K.ink).lineLimit(1).minimumScaleFactor(0.75)
                        Text("\(g.payment(movements, due: due).money) · \(when)").font(.kuki(13, .semibold)).foregroundStyle(K.muted).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(.rect)
            }
            .accessibilityHint("Ver el detalle de \(g.name)")
            Button {
                let previous = g.lastSkippedDue
                let context = context
                withAnimation(.snappy) { g.lastSkippedDue = due }
                try? context.save()
                UndoToast.shared.show("Te recuerdo la próxima cuota de \(g.name)") {
                    withAnimation(.snappy) { g.lastSkippedDue = previous }
                    try? context.save()
                }
            } label: {
                Text("Aún no").font(.kuki(14, .bold)).foregroundStyle(K.ink).lineLimit(1).fixedSize()
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(K.line, in: .capsule)
            }
            .accessibilityLabel("Todavía no la he pagado")
            Button { contributing = Contribution(goal: g, suggested: g.payment(movements, due: due)) } label: {
                Text("Sí").font(.kuki(14, .bold)).foregroundStyle(K.onButton)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(K.button, in: .capsule)
            }
            .accessibilityLabel("Sí, anotar el abono")
        }
        .buttonStyle(.plain)
        .padding(12)
        .kukiCard(radius: 20)
    }

    private func paidQuestion(_ f: FixedExpense, due: Date) -> some View {
        let cal = Calendar.current
        let when = cal.isDateInToday(due) ? "se cobra hoy" : cal.isDateInYesterday(due) ? "tocaba ayer"
            : "tocaba el " + due.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_CO")))
        return HStack(spacing: 12) {
            FixedGlyph(icon: f.icon, size: 15)
                .frame(width: 38, height: 38).background(f.color, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 1) {
                Text("¿Ya se pagó \(f.name)?").font(.kuki(15, .heavy)).foregroundStyle(K.ink).lineLimit(1).minimumScaleFactor(0.8)
                Text("\(f.amount.money) · \(when)").font(.kuki(13, .semibold)).foregroundStyle(K.muted).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { resolve(f, due: due, paid: false) } label: {
                Text("No").font(.kuki(14, .bold)).foregroundStyle(K.ink)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(K.line, in: .capsule)
            }
            .accessibilityLabel("No se ha cobrado")
            Button { resolve(f, due: due, paid: true) } label: {
                Text("Sí").font(.kuki(14, .bold)).foregroundStyle(K.onButton)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(K.button, in: .capsule)
            }
            .accessibilityLabel("Sí, anotar el pago")
        }
        .buttonStyle(.plain)
        .padding(12)
        .kukiCard(radius: 20)
    }

    /// Sí: anota el gasto con la fecha del cobro. No: deja de preguntar por ese cobro.
    private func resolve(_ f: FixedExpense, due: Date, paid: Bool) {
        let context = context
        let previous = f.lastPaidDue
        var added: Movement?
        if paid {
            let cal = Calendar.current
            let date = cal.isDateInToday(due) ? Date.now : cal.date(bySettingHour: 12, minute: 0, second: 0, of: due)!
            let m = Movement(title: f.name, category: f.category, amount: -f.amount, date: date,
                             source: "fixed", paymentMethod: f.paymentMethod)
            m.iconOverride = f.icon
            m.hexOverride = f.hex
            // Con tarjeta de crédito: el cobro suma a la deuda de la tarjeta (1 cuota)
            m.chargedDebtID = PaymentMethod.debtFor(label: m.paymentMethod, amount: m.amount)
            context.insert(m)
            added = m
        }
        withAnimation(.snappy) { f.lastPaidDue = due }
        try? context.save()
        if paid { Store.didChange() }
        UndoToast.shared.show(paid ? "Anoté \(f.name) · -\(f.amount.money)" : "Listo, no te pregunto más por \(f.name)") {
            if let added { context.delete(added) }
            withAnimation(.snappy) { f.lastPaidDue = previous }
            try? context.save()
            Store.didChange()
        }
    }

    private func upcomingChip(icon: String, color: Color, name: String, days: Int, amount: Int) -> some View {
        HStack(spacing: 10) {
            FixedGlyph(icon: icon, size: 14)
                .frame(width: 34, height: 34).background(color, in: .rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.kuki(15, .bold)).foregroundStyle(K.ink).lineLimit(1)
                Text("\(days == 0 ? "Hoy" : days == 1 ? "Mañana" : "En \(days) días") · \(amount.money)")
                    .font(.kuki(13, .semibold)).foregroundStyle(days <= 1 ? K.coral : K.muted).lineLimit(1)
            }
        }
        .padding(.leading, 8).padding(.trailing, 14).padding(.vertical, 8)
        .kukiCard(radius: 18)
    }

    private var header: some View {
        HStack {
            Text("kuki")
                .font(.kuki(36, .black))
                .foregroundStyle(K.ink)
            Spacer()
            HStack(spacing: 8) {
                LevelBadge(records: movements.count)
                StreakBadge(dates: movements.map(\.date))
            }
        }
        .padding(.top, 8)
    }

    private var hero: some View {
        let days = Stats.daysLeftInMonth()
        // Con cuenta principal manda su saldo real; sin ella, el balance del mes (entró − gastado)
        let cash = Stats.cash(movements)
        let value = cash ?? left
        let ok = value >= 0
        let m = Stats.month(movements)
        return HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(cash != nil ? "Tienes" : ok ? "Te quedan" : "Te pasaste por").font(.kuki(26, .heavy))
                Highlight(text: (cash != nil && !ok ? "-" : "") + abs(value).money.replacingOccurrences(of: "$ ", with: "$").replacingOccurrences(of: "$\u{00A0}", with: "$"),
                          color: ok ? K.yellow : K.coral, tight: true)
                    .font(.kuki(32, .black))
                    .tracking(-1) // la letra redonda separa mucho los dígitos
                    .lineLimit(1)
                    .minimumScaleFactor(0.5) // en pantallas angostas se achica en vez de partirse
                    .contentTransition(.numericText())
                    .animation(.snappy, value: value)
                Text(cash.map { cashSubtitle($0, days: days) } ?? subtitle(ok: ok, days: days))
                    .font(.kuki(14, .semibold))
                    .opacity(0.75)
                    .padding(.top, 4)
                if cash != nil, m.income > 0 || m.spent > 0 {
                    Text("Este mes: entró \(m.income.money) · gastaste \(m.spent.money)")
                        .font(.kuki(12, .bold)).lineLimit(2).minimumScaleFactor(0.85)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(K.mintSoft, in: .rect(cornerRadius: 12))
                        .padding(.top, 2)
                }
            }
            .layoutPriority(1) // el texto manda; el compañero cede espacio
            Spacer(minLength: 0)
            // Tocar al compañero abre el análisis, que crece desde él
            Button { showStats = true } label: {
                Mascot(size: UIScreen.main.bounds.width < 400 ? 92 : 110)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "chart.pie.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(K.inkDeep)
                            .frame(width: 30, height: 30)
                            .background(K.yellow, in: .circle)
                            .overlay(Circle().stroke(K.mint, lineWidth: 3))
                    }
            }
            .buttonStyle(.plain)
            .zoomSource("stats", in: zoom)
            .accessibilityLabel("Ver análisis de tu mes")
            .sensoryFeedback(.impact(weight: .medium), trigger: showStats)
        }
        .foregroundStyle(K.inkDeep)
        .padding(.vertical, 18)
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, minHeight: 170)
        .background {
            ZStack(alignment: .trailing) {
                K.mint
                Circle().fill(K.mintSoft).frame(width: 230).offset(x: 60)
            }
        }
        .clipShape(.rect(cornerRadius: 30))
    }

    private func cashSubtitle(_ cash: Int, days: Int) -> String {
        if cash <= 0 { return "Tu cuenta está en rojo: revisa los gastos" }
        return days == 1 ? "\(cash.money) para hoy, último día del mes" : "\((cash / days).money) al día por \(days) días"
    }

    private func subtitle(ok: Bool, days: Int) -> String {
        let m = Stats.month(movements)
        if m.income == 0 { return "Anota lo que te entra y Kuki calcula cuánto te queda" }
        if !ok { return "Gastaste más de lo que te entró este mes" }
        return days == 1 ? "\(left.money) para hoy, último día del mes" : "\((left / days).money) al día por \(days) días"
    }

    /// "Tu plan": la próxima deuda a atacar (o la meta de ahorro) y qué hacer este mes.
    /// Sin deudas ni metas, invita a crear la primera.
    @ViewBuilder private var planCard: some View {
        let debts = goals.filter { $0.kind == .debt && $0.target > $0.progress(movements) }
        let ready = debts.filter { $0.payment(movements) > 0 }.map { $0.engineDebt(movements) }
        let suggestions = Planner.thisMonth(movements: movements, goals: goals, fixed: fixed).suggestions
        if !ready.isEmpty, let plan = DebtEngine.plan(ready, extra: 0, strategy: .avalanche),
           let first = debts.first(where: { $0.uid == plan.order.first }) {
            let extra = suggestions.first { $0.goalID == first.uid }?.amount ?? 0
            Button { showDebtPlan = true } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("TU PLAN").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                        Spacer()
                        Text("Libre de deudas en \(monthYear(plan.months))").font(.kuki(13, .heavy)).foregroundStyle(K.ink)
                    }
                    HStack(spacing: 12) {
                        Image(systemName: first.symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(K.inkDeep)
                            .frame(width: 46, height: 46).background(first.color, in: .rect(cornerRadius: 15))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ataca primero \(first.name)").font(.kuki(16, .heavy)).foregroundStyle(K.ink).lineLimit(2)
                            Text(extra > 0 ? "Este mes puedes abonarle \(extra.money) extra"
                                           : first.interestRate > 0 ? "Es la que más interés cobra (\(first.interestRate.formatted(.number.precision(.fractionLength(0...1))))% EA)"
                                                                    : "Paga sus cuotas a tiempo y abónale lo que te sobre")
                                .font(.kuki(13, .semibold)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(K.muted)
                    }
                    if extra > 0 {
                        Button { contributing = Contribution(goal: first, suggested: extra) } label: {
                            Text("Abonar \(extra.money)").font(.kuki(15, .bold)).foregroundStyle(K.onButton)
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .background(K.button, in: .capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .kukiCard()
            }
            .buttonStyle(.plain)
        } else if let saving = goals.first(where: { $0.kind == .saving && $0.target > $0.progress(movements) }), debts.isEmpty {
            let done = saving.progress(movements)
            let extra = suggestions.first { $0.goalID == saving.uid }?.amount ?? 0
            Button { contributing = Contribution(goal: saving, suggested: extra > 0 ? extra : nil) } label: {
                VStack(alignment: .leading, spacing: 10) {
                    Text("TU PLAN").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                    HStack(spacing: 12) {
                        Image(systemName: saving.symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(K.inkDeep)
                            .frame(width: 46, height: 46).background(saving.color, in: .rect(cornerRadius: 15))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(saving.name).font(.kuki(16, .heavy)).foregroundStyle(K.ink)
                            Text(extra > 0 ? "Este mes puedes apartar \(extra.money)" : "Llevas \(done.money) de \(saving.target.money)")
                                .font(.kuki(13, .semibold)).foregroundStyle(K.muted)
                        }
                        Spacer(minLength: 4)
                        Text("Abonar").font(.kuki(14, .bold)).foregroundStyle(K.onButton)
                            .padding(.horizontal, 14).padding(.vertical, 8).background(K.button, in: .capsule)
                    }
                    KukiProgress(value: saving.target > 0 ? min(1, Double(done) / Double(saving.target)) : 0)
                }
                .padding(16)
                .kukiCard()
            }
            .buttonStyle(.plain)
        } else if goals.isEmpty && !planCardHidden {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Text("Arma tu plan").font(.kuki(18, .heavy)).foregroundStyle(K.ink)
                    Spacer()
                    // ponytail: se oculta para siempre; el plan sigue en Metas
                    Button { withAnimation(.snappy) { planCardHidden = true } } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(K.muted)
                            .frame(width: 28, height: 28).background(K.bg, in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cerrar")
                }
                Text("Agrega lo que debes o lo que quieres lograr y Kuki te dice qué hacer cada mes.")
                    .font(.kuki(14, .medium)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    startChip("Una deuda", icon: "creditcard.fill", hex: 0xFFB8A3) {
                        editingGoal = GoalDraft(kind: .debt, name: "", icon: "creditcard.fill", hex: 0xFFB8A3)
                    }
                    startChip("Una meta", icon: "target", hex: 0x8BE5B6) {
                        editingGoal = GoalDraft(kind: .saving, name: "", icon: "target", hex: 0x8BE5B6)
                    }
                    startChip("Gastos fijos", icon: "repeat", hex: 0xC9B6FF) { showFixed = true }
                }
            }
            .padding(16)
            .kukiCard()
        }
    }

    private func startChip(_ title: String, icon: String, hex: UInt, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(K.inkDeep)
                    .frame(width: 38, height: 38).background(Color(hex: hex), in: .rect(cornerRadius: 12))
                Text(title).font(.kuki(13, .bold)).foregroundStyle(K.ink).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(K.bg, in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func monthYear(_ months: Int) -> String {
        (Calendar.current.date(byAdding: .month, value: months, to: .now) ?? .now)
            .formatted(.dateTime.month(.abbreviated).year().locale(Locale(identifier: "es_CO")))
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Últimos movimientos").font(.kuki(20, .heavy))
                Spacer()
                if !movements.isEmpty {
                    Button("Ver todo") { showAll = true }
                        .font(.kuki(15))
                }
            }
            .foregroundStyle(K.ink)

            if movements.isEmpty {
                EmptyMovements()
            } else {
                MovementList(items: Array(movements.prefix(5)))
            }
        }
    }
}

/// El nivel arriba, junto a la racha: sube anotando. Al tocarlo muestra el nombre y cuánto falta.
struct LevelBadge: View {
    let records: Int
    @State private var show = false

    var body: some View {
        let lvl = Stats.level(records: records)
        Button { show = true } label: {
            HStack(spacing: 5) {
                Image(systemName: "star.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(K.yellow)
                    .symbolEffect(.bounce, value: lvl.number)
                Text("\(lvl.number)")
                    .font(.kuki(20, .black))
                    .foregroundStyle(K.ink)
                    .contentTransition(.numericText(value: Double(lvl.number)))
            }
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(K.card, in: .capsule)
            .overlay(Capsule().stroke(K.yellow.opacity(0.7), lineWidth: 1.5))
            .animation(.spring(duration: 0.4, bounce: 0.5), value: lvl.number)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: lvl.number) { old, new in new > old }
        .accessibilityLabel("Nivel \(lvl.number), \(lvl.name)")
        .popover(isPresented: $show) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Nivel \(lvl.number) · \(lvl.name)").font(.kuki(18, .heavy)).foregroundStyle(K.ink)
                KukiProgress(value: lvl.progress)
                Text(lvl.next.map { "Anota \(lvl.missing) más para llegar a \($0)" } ?? "¡Llegaste al nivel más alto! 🎉")
                    .font(.kuki(14, .semibold)).foregroundStyle(K.muted)
            }
            .padding(20)
            .frame(width: 280)
            .presentationCompactAdaptation(.popover)
        }
    }
}

/// La racha arriba, estilo Duolingo: la llama se prende cuando ya anotaste hoy y salta cuando sube.
/// Al tocarla muestra la semana; si hoy no gastaste nada, se marca el día sin gastos y la racha sigue.
struct StreakBadge: View {
    let dates: [Date]
    @AppStorage(Store.noSpendKey, store: Store.defaults) private var noSpendRaw = ""
    @State private var showWeek = false

    var body: some View {
        let cal = Calendar.current
        let moved = Set(dates.map { cal.startOfDay(for: $0) })
        let calm = Set(Store.noSpendDays(noSpendRaw).map { cal.startOfDay(for: $0) }).subtracting(moved)
        let streak = Stats.streak(Array(moved) + Array(calm))
        let today = cal.startOfDay(for: .now)
        let lit = moved.contains(today) || calm.contains(today)
        let calmThisMonth = calm.filter { cal.isDate($0, equalTo: today, toGranularity: .month) }.count
        Button { showWeek = true } label: {
            HStack(spacing: 5) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(lit ? AnyShapeStyle(LinearGradient(colors: [K.yellow, K.coral], startPoint: .top, endPoint: .bottom))
                                         : AnyShapeStyle(K.muted.opacity(0.5)))
                    .symbolEffect(.bounce, value: streak)
                Text("\(streak)")
                    .font(.kuki(20, .black))
                    .foregroundStyle(lit ? K.coral : K.muted)
                    .contentTransition(.numericText(value: Double(streak)))
            }
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(K.card, in: .capsule)
            .overlay(Capsule().stroke(lit ? K.coral.opacity(0.5) : K.line, lineWidth: 1.5))
            .animation(.spring(duration: 0.4, bounce: 0.5), value: streak)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: streak) { old, new in new > old }
        .accessibilityLabel("Racha de \(streak) \(streak == 1 ? "día" : "días")")
        .popover(isPresented: $showWeek) {
            VStack(spacing: 14) {
                Text(streak == 0 ? "Empieza tu racha" : "\(streak) \(streak == 1 ? "día" : "días") de racha")
                    .font(.kuki(18, .heavy)).foregroundStyle(K.ink)
                    .contentTransition(.numericText(value: Double(streak)))
                HStack(spacing: 2) {
                    ForEach((0..<7).reversed(), id: \.self) { back in
                        let d = cal.date(byAdding: .day, value: -back, to: today)!
                        let tint = moved.contains(d) ? K.coral : calm.contains(d) ? K.income : back == 0 ? K.muted : K.line
                        VStack(spacing: 6) {
                            Text(d.formatted(.dateTime.weekday(.narrow).locale(Locale(identifier: "es_CO"))).uppercased())
                                .font(.kuki(12, .bold)).foregroundStyle(back == 0 ? K.ink : K.muted)
                            Image(systemName: moved.contains(d) ? "flame.fill" : calm.contains(d) ? "leaf.fill" : "circle")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(tint)
                                .frame(width: 30, height: 30)
                                .background(tint == K.line || tint == K.muted ? .clear : tint.opacity(0.12), in: .circle)
                                .symbolEffect(.bounce, value: calm.contains(d))
                        }
                        // Hoy va resaltado para que se sepa en qué día estás
                        .padding(.horizontal, 4).padding(.vertical, 6)
                        .background(back == 0 ? K.mint.opacity(0.25) : .clear, in: .capsule)
                        .accessibilityAddTraits(back == 0 ? .isSelected : [])
                    }
                }
                if moved.contains(today) {
                    Text("¡Ya anotaste hoy! Vuelve mañana 🐷").font(.kuki(14, .semibold)).foregroundStyle(K.muted)
                } else if calm.contains(today) {
                    HStack(spacing: 6) {
                        Text("Hoy: día sin gastos 🌿").font(.kuki(14, .semibold)).foregroundStyle(K.income)
                        Button("Deshacer") { mark(false) }.font(.kuki(14, .bold)).foregroundStyle(K.muted)
                    }
                } else {
                    Text("Anota algo hoy para no perderla").font(.kuki(14, .semibold)).foregroundStyle(K.muted)
                    Button { mark(true) } label: { Text("Hoy no gasté 🙌").frame(maxWidth: .infinity) }
                        .buttonStyle(PrimaryButton())
                }
                if calmThisMonth > 0 {
                    Text("Este mes: \(calmThisMonth) \(calmThisMonth == 1 ? "día" : "días") sin gastos")
                        .font(.kuki(13, .semibold)).foregroundStyle(K.muted)
                }
            }
            .padding(20)
            .frame(width: 320)
            .presentationCompactAdaptation(.popover)
            .presentationBackground(K.card)
        }
    }

    private func mark(_ on: Bool) {
        withAnimation(.snappy) { Store.setNoSpend(on) }
        Store.didChange(recordedToday: false)
    }
}

// MARK: - Piezas compartidas con la pestaña Movimientos

struct MovementList: View {
    let items: [Movement]
    @Environment(\.modelContext) private var context
    @State private var detail: Movement?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, m in
                if i > 0 { Rectangle().fill(K.line).frame(height: 1).padding(.horizontal, 16) }
                SwipeToDelete(onDelete: { delete(m) }, onTap: { detail = m }) { MovementRow(m: m) }
            }
        }
        .clipShape(.rect(cornerRadius: 26))
        .kukiCard()
        .sheet(item: $detail) { m in
            MovementDetail(m: m) { detail = nil; delete(m) }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func delete(_ m: Movement) {
        let copy = (m.title, m.category, m.amount, m.date, m.source, m.paymentMethod)
        let extra = (m.customCategory, m.goalID, m.iconOverride, m.hexOverride, m.chargedDebtID, m.installments)
        let split = (m.owed, m.owedPaid, m.isTransfer)
        // Guardar el contexto ya: esta vista puede desaparecer (lista vacía) antes de tocar «Deshacer»
        let context = context
        withAnimation(.snappy) { context.delete(m) }
        try? context.save()
        Store.didChange()
        UndoToast.shared.show("Borré \(copy.0) \(Pet.current.emoji)") {
            let back = Movement(title: copy.0, category: copy.1, amount: copy.2, date: copy.3,
                                source: copy.4, paymentMethod: copy.5, customCategory: extra.0)
            back.goalID = extra.1; back.iconOverride = extra.2; back.hexOverride = extra.3; back.chargedDebtID = extra.4; back.installments = extra.5
            (back.owed, back.owedPaid, back.isTransfer) = split
            context.insert(back)
            try? context.save()
            Store.didChange()
        }
    }
}

/// Fila que se desliza a la izquierda y deja ver una papelera coral. Deslizar del todo borra directo.
struct SwipeToDelete<Content: View>: View {
    let onDelete: () -> Void
    var onTap: () -> Void = {}
    @ViewBuilder var content: Content
    @State private var offset: CGFloat = 0
    @State private var dragging = false
    private let open: CGFloat = -84

    var body: some View {
        ZStack(alignment: .trailing) {
            Button(action: onDelete) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(K.inkDeep)
                    .frame(width: 52, height: 52)
                    .background(K.coral, in: .circle)
                    .scaleEffect(min(1, -offset / -open))
            }
            .padding(.trailing, 16)
            .opacity(offset < -8 ? 1 : 0)
            .accessibilityLabel("Eliminar")

            content
                .background(K.card)
                .contentShape(.rect)
                .onTapGesture { if offset != 0 { withAnimation(.snappy) { offset = 0 } } else { onTap() } }
                .offset(x: offset) // al final: el área táctil se mueve con la fila y deja libre la papelera
        }
        .clipped()
        .horizontalSwipe(changed: drag, ended: release)
        .sensoryFeedback(.impact(weight: .medium), trigger: offset == open)
        .accessibilityAction(named: "Eliminar", onDelete)
    }

    private func drag(_ dx: CGFloat) {
        dragging = true
        let base = offset == open && dx > 0 ? open : 0
        offset = min(0, base + dx)
    }

    private func release() {
        guard dragging else { return }
        dragging = false
        withAnimation(.snappy) {
            if offset < -220 { onDelete() }
            else { offset = offset < open / 2 ? open : 0 }
        }
    }
}

private extension View {
    /// Arrastre horizontal que no le roba el scroll al ScrollView.
    /// Desde iOS 18 un DragGesture de SwiftUI dentro de un ScrollView frena los deslizamientos rápidos,
    /// así que ahí se usa un pan de UIKit que solo arranca si el gesto empieza horizontal.
    @ViewBuilder func horizontalSwipe(changed: @escaping (CGFloat) -> Void, ended: @escaping () -> Void) -> some View {
        if #available(iOS 18, *) {
            gesture(HorizontalPan(changed: changed, ended: ended))
        } else {
            simultaneousGesture(
                DragGesture(minimumDistance: 20)
                    .onChanged { g in
                        guard abs(g.translation.width) > abs(g.translation.height) else { return }
                        changed(g.translation.width)
                    }
                    .onEnded { _ in ended() }
            )
        }
    }
}

@available(iOS 18, *)
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let changed: (CGFloat) -> Void
    let ended: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .changed: changed(pan.translation(in: pan.view).x)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y) // vertical → lo maneja el ScrollView
        }
    }
}

/// Aviso flotante con «Deshacer», al estilo Kuki.
@MainActor @Observable
final class UndoToast {
    static let shared = UndoToast()
    private(set) var message: String?
    private var undo: (() -> Void)?
    private var task: Task<Void, Never>?

    func show(_ message: String, undo: @escaping () -> Void) {
        task?.cancel()
        withAnimation(.spring(duration: 0.35)) { self.message = message }
        self.undo = undo
        task = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            dismiss()
        }
    }

    func performUndo() {
        undo?()
        dismiss()
    }

    func dismiss() {
        task?.cancel()
        undo = nil
        withAnimation(.spring(duration: 0.35)) { message = nil }
    }
}

struct UndoToastView: View {
    @State private var toast = UndoToast.shared

    var body: some View {
        if let message = toast.message {
            HStack(spacing: 12) {
                Text(message).font(.kuki(15, .semibold)).lineLimit(1)
                Spacer(minLength: 8)
                Button("Deshacer") { withAnimation { toast.performUndo() } }
                    .font(.kuki(15, .heavy))
                    .foregroundStyle(K.inkDeep)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(K.yellow, in: .capsule)
            }
            .foregroundStyle(.white)
            .padding(.leading, 18)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .background(K.inkDeep, in: .capsule)
            .padding(.horizontal, 20)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .sensoryFeedback(.warning, trigger: message)
        }
    }
}

struct MovementRow: View {
    let m: Movement

    var body: some View {
        HStack(spacing: 14) {
            FixedGlyph(icon: m.displayIcon, size: 20)
                .frame(width: 48, height: 48)
                .background(m.displayColor, in: .rect(cornerRadius: 15))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(m.title.isEmpty ? m.categoryName : m.title).font(.kuki(17)).foregroundStyle(K.ink).lineLimit(1)
                    if Review.contains(m.uid) {
                        Text("Por revisar").font(.kuki(11, .heavy)).foregroundStyle(K.inkDeep)
                            .padding(.horizontal, 7).padding(.vertical, 3).background(K.yellow, in: .capsule)
                            .fixedSize()
                    }
                }
                let date = m.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_CO")))
                let parts = [m.title == m.categoryName || m.title.isEmpty ? nil : m.categoryName, date,
                             m.paymentMethod.isEmpty ? m.sourceLabel : m.paymentMethod]
                Text(parts.compactMap { $0 }.joined(separator: " · ")).lineLimit(1)
                    .font(.kuki(14, .medium))
                    .foregroundStyle(K.muted)
            }
            Spacer()
            Text(m.amount > 0 ? "+" + m.amount.money : m.amount.money)
                .font(.kuki(16, .heavy))
                .foregroundStyle(m.amount > 0 ? K.income : K.ink)
        }
        .padding(16)
    }
}

struct EmptyMovements: View {
    var body: some View {
        VStack(spacing: 8) {
            Text(Pet.current.emoji).font(.system(size: 44))
            Text("Aún no hay movimientos").font(.kuki(17)).foregroundStyle(K.ink)
            Text("Agrega tu primer gasto y empieza tu racha 🔥")
                .font(.kuki(14, .medium))
                .foregroundStyle(K.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .kukiCard()
    }
}

#Preview {
    RootView().modelContainer(for: Movement.self, inMemory: true)
}

/// Transición "zoom" desde el compañero (iOS 18+). En iOS 17 se abre con la animación normal.
private extension View {
    @ViewBuilder func zoomSource(_ id: String, in ns: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) { matchedTransitionSource(id: id, in: ns) } else { self }
    }
    @ViewBuilder func zoomTransition(from id: String, in ns: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) { navigationTransition(.zoom(sourceID: id, in: ns)) } else { self }
    }
}

// MARK: - Detalle de un movimiento

struct MovementDetail: View {
    let m: Movement
    let onDelete: () -> Void
    @Query private var goals: [Goal]
    @State private var picking = false
    @State private var category = Category.other
    @State private var custom: CustomCategory?

    var body: some View {
        let es = Locale(identifier: "es_CO")
        let goal = m.goalID.isEmpty ? nil : goals.first { $0.uid == m.goalID }
        ScrollView {
            VStack(spacing: 18) {
                SheetHeader(title: "Movimiento")
                VStack(spacing: 10) {
                    FixedGlyph(icon: m.displayIcon, size: 28)
                        .frame(width: 72, height: 72)
                        .background(m.displayColor, in: .rect(cornerRadius: 22))
                    Text(m.title).font(.kuki(22, .heavy)).foregroundStyle(K.ink).multilineTextAlignment(.center)
                    Highlight(text: m.amount > 0 ? "+" + m.amount.money : m.amount.money,
                              color: m.amount > 0 ? K.mintSoft : K.yellow, tight: true)
                        .font(.kuki(32, .black)).foregroundStyle(K.inkDeep)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 0) {
                    row("Fecha", { let t = m.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(es)); return t.prefix(1).uppercased() + t.dropFirst() }())
                    RowDivider().padding(.leading, -48)
                    row("Hora", m.date.formatted(.dateTime.hour().minute().locale(es)))
                    RowDivider().padding(.leading, -48)
                    if m.amount > 0 || !m.goalID.isEmpty || m.isTransfer {
                        row(m.amount > 0 ? "Tipo" : "Categoría", m.amount > 0 ? "Ingreso" : m.categoryName)
                    } else {
                        Button { category = m.category; custom = CustomCategory.all.first { $0.id == m.customCategory }; picking = true } label: {
                            HStack(spacing: 8) {
                                row("Categoría", m.categoryName)
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(K.muted)
                                    .padding(.trailing, 16).padding(.leading, -14)
                            }
                            .background(Review.contains(m.uid) ? K.yellow.opacity(0.35) : .clear)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    if !m.paymentMethod.isEmpty {
                        RowDivider().padding(.leading, -48)
                        row("Medio de pago", m.paymentMethod)
                    }
                    RowDivider().padding(.leading, -48)
                    row("Cómo se anotó", m.sourceLabel ?? "A mano")
                    if let goal {
                        RowDivider().padding(.leading, -48)
                        row(goal.kind == .debt ? "Abono a la deuda" : "Abono a la meta", goal.name)
                    }
                    if let card = goals.first(where: { !m.chargedDebtID.isEmpty && $0.uid == m.chargedDebtID }) {
                        RowDivider().padding(.leading, -48)
                        row("Suma a la deuda", card.name)
                    }
                    if m.isTransfer {
                        RowDivider().padding(.leading, -48)
                        row(m.amount > 0 ? "Cuenta como ingreso" : "Cuenta como gasto",
                            m.amount > 0 ? "No: te devolvieron" : "No: es pago de tarjeta")
                    }
                    if m.amount < 0 && !m.isTransfer && m.goalID.isEmpty {
                        RowDivider().padding(.leading, -48)
                        SplitRow(people: Binding(get: { Split.people(m) }, set: { n in
                            m.owed = Split.owed(-m.amount, people: n)
                            m.owedPaid = min(m.owedPaid, m.owed)
                            try? m.modelContext?.save()
                            Store.didChange()
                        }), total: -m.amount)
                        if m.owed > 0 {
                            RowDivider().padding(.leading, -48)
                            row("Te deben", m.owedLeft > 0 ? m.owedLeft.money : "Ya te pagaron ✓")
                        }
                    }
                }
                .kukiCard()

                Button(role: .destructive, action: onDelete) {
                    Label("Eliminar movimiento", systemImage: "trash")
                        .font(.kuki(16, .bold)).foregroundStyle(K.coral)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                }
                .buttonStyle(.plain)
            }
            .padding(20)
        }
        .background(K.bg)
        .sheet(isPresented: $picking) {
            CategoryPickerSheet(category: $category, custom: $custom) {
                m.category = category
                m.customCategory = custom?.id ?? ""
                try? m.modelContext?.save()
                Review.uids.remove(m.uid)
                Store.didChange()
            }
            .presentationDetents([.medium, .large])
        }
        .onDisappear { Review.uids.remove(m.uid) } // ya lo vio: deja de estar «Por revisar»
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).font(.kuki(15, .semibold)).foregroundStyle(K.muted)
            Spacer(minLength: 8)
            Text(value).font(.kuki(15, .bold)).foregroundStyle(K.ink).multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }
}
