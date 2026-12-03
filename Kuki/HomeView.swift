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
                Button { showDiagnosis = true } label: {
                    DiagnosisRow(result: Diagnosis.evaluate(movements: movements, goals: goals, fixed: fixed))
                }
                .buttonStyle(.plain)
                upcoming
                levelCard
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
        .sheet(isPresented: $showFixed) { FixedExpensesView() }
        .sheet(item: $contributing) { ContributeSheet(contribution: $0).presentationDetents([.medium]) }
        .sheet(isPresented: $showDiagnosis) { DiagnosisView() }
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
            guard g.monthlyPayment > 0, g.target > g.progress(movements), let due = g.nextPayment(),
                  (1...7).contains(days(due)), !g.isPaid(due: due, movements) else { return nil }
            return (g.uid, g.symbol, g.color, "Cuota \(g.name)", days(due), min(g.monthlyPayment, g.target - g.progress(movements)),
                    { contributing = Contribution(goal: g, suggested: g.monthlyPayment) })
        }
        return (fixedSoon + debtSoon).sorted { $0.days < $1.days }
    }

    /// Sí: abre Abonar con la cuota (la persona confirma el monto). Todavía no: deja de preguntar por esa cuota.
    private func debtQuestion(_ g: Goal, due: Date) -> some View {
        let cal = Calendar.current
        let when = cal.isDateInToday(due) ? "se paga hoy" : cal.isDateInYesterday(due) ? "tocaba ayer"
            : "tocaba el " + due.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_CO")))
        return HStack(spacing: 12) {
            Image(systemName: g.symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(K.inkDeep)
                .frame(width: 38, height: 38).background(g.color, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 1) {
                Text("¿Ya pagaste la cuota de \(g.name)?").font(.kuki(15, .heavy)).foregroundStyle(K.ink).lineLimit(1).minimumScaleFactor(0.75)
                Text("\(g.monthlyPayment.money) · \(when)").font(.kuki(13, .semibold)).foregroundStyle(K.muted).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button {
                withAnimation(.snappy) { g.lastSkippedDue = due }
                try? context.save()
            } label: {
                Text("Aún no").font(.kuki(14, .bold)).foregroundStyle(K.ink).lineLimit(1).fixedSize()
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(K.line, in: .capsule)
            }
            .accessibilityLabel("Todavía no la he pagado")
            Button { contributing = Contribution(goal: g, suggested: g.monthlyPayment) } label: {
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
        if paid {
            let cal = Calendar.current
            let date = cal.isDateInToday(due) ? Date.now : cal.date(bySettingHour: 12, minute: 0, second: 0, of: due)!
            context.insert(Movement(title: f.name, category: f.category, amount: -f.amount, date: date,
                                    source: "fixed", paymentMethod: f.paymentMethod))
        }
        withAnimation(.snappy) { f.lastPaidDue = due }
        try? context.save()
        if paid { Store.didChange() }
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
            Label("Tus datos, en tu iPhone", systemImage: "iphone")
                .font(.kuki(13, .semibold))
                .foregroundStyle(K.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(K.card, in: .capsule)
                .overlay(Capsule().stroke(K.line, lineWidth: 1.5))
        }
        .padding(.top, 8)
    }

    private var hero: some View {
        let ok = left >= 0
        let days = Stats.daysLeftInMonth()
        return HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(ok ? "Te quedan" : "Te pasaste por").font(.kuki(26, .heavy))
                Highlight(text: abs(left).money.replacingOccurrences(of: "$ ", with: "$").replacingOccurrences(of: "$\u{00A0}", with: "$"),
                          color: ok ? K.yellow : K.coral, tight: true)
                    .font(.kuki(32, .black))
                    .tracking(-1) // la letra redonda separa mucho los dígitos
                    .lineLimit(1)
                    .minimumScaleFactor(0.5) // en pantallas angostas se achica en vez de partirse
                    .contentTransition(.numericText())
                    .animation(.snappy, value: left)
                Text(subtitle(ok: ok, days: days))
                    .font(.kuki(14, .semibold))
                    .opacity(0.75)
                    .padding(.top, 4)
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

    private func subtitle(ok: Bool, days: Int) -> String {
        let m = Stats.month(movements)
        if m.income == 0 { return "Anota lo que te entra y Kuki calcula cuánto te queda" }
        if !ok { return "Gastaste más de lo que te entró este mes" }
        return days == 1 ? "\(left.money) para hoy, último día del mes" : "\((left / days).money) al día por \(days) días"
    }

    private var levelCard: some View {
        let lvl = Stats.level(records: movements.count)
        let streak = Stats.streak(movements.map(\.date))
        return HStack(spacing: 16) {
            VStack(spacing: 0) {
                Text("NIVEL").font(.kuki(11, .heavy))
                Text("\(lvl.number)").font(.kuki(30, .black))
            }
            .frame(width: 70, height: 70)
            .foregroundStyle(K.inkDeep)
            .background(K.yellow, in: .rect(cornerRadius: 20))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(lvl.name).font(.kuki(18, .heavy))
                    Spacer()
                    Text("🔥 \(streak) \(streak == 1 ? "día" : "días")")
                        .font(.kuki(14))
                        .foregroundStyle(K.coral)
                }
                KukiProgress(value: lvl.progress)
                    .animation(.spring, value: lvl.progress)
                Text(lvl.next.map { "\(lvl.missing) \(lvl.missing == 1 ? "registro" : "registros") más para Nivel \(lvl.number + 1) · \($0)" } ?? "¡Nivel máximo! 🏆")
                    .font(.kuki(13, .medium))
                    .foregroundStyle(K.muted)
            }
        }
        .foregroundStyle(K.ink)
        .padding(18)
        .kukiCard()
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

// MARK: - Piezas compartidas con la pestaña Movimientos

struct MovementList: View {
    let items: [Movement]
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, m in
                if i > 0 { Rectangle().fill(K.line).frame(height: 1).padding(.horizontal, 16) }
                SwipeToDelete { delete(m) } content: { MovementRow(m: m) }
            }
        }
        .clipShape(.rect(cornerRadius: 26))
        .kukiCard()
    }

    private func delete(_ m: Movement) {
        let copy = (m.title, m.category, m.amount, m.date, m.source, m.paymentMethod)
        // Guardar el contexto ya: esta vista puede desaparecer (lista vacía) antes de tocar «Deshacer»
        let context = context
        withAnimation(.snappy) { context.delete(m) }
        try? context.save()
        Store.didChange()
        UndoToast.shared.show("Borré \(copy.0) \(Pet.current.emoji)") {
            context.insert(Movement(title: copy.0, category: copy.1, amount: copy.2, date: copy.3,
                                    source: copy.4, paymentMethod: copy.5))
            try? context.save()
            Store.didChange()
        }
    }
}

/// Fila que se desliza a la izquierda y deja ver una papelera coral. Deslizar del todo borra directo.
struct SwipeToDelete<Content: View>: View {
    let onDelete: () -> Void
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
                .onTapGesture { if offset != 0 { withAnimation(.snappy) { offset = 0 } } }
                .offset(x: offset) // al final: el área táctil se mueve con la fila y deja libre la papelera
        }
        .clipped()
        .simultaneousGesture(
            DragGesture(minimumDistance: 20)
                .onChanged { g in
                    // Solo gestos horizontales; los verticales son para hacer scroll
                    guard abs(g.translation.width) > abs(g.translation.height) else { return }
                    dragging = true
                    let base = offset == open && g.translation.width > 0 ? open : 0
                    offset = min(0, base + g.translation.width)
                }
                .onEnded { g in
                    guard dragging else { return }
                    dragging = false
                    withAnimation(.snappy) {
                        if offset < -220 { onDelete() }
                        else { offset = offset < open / 2 ? open : 0 }
                    }
                }
        )
        .sensoryFeedback(.impact(weight: .medium), trigger: offset == open)
        .accessibilityAction(named: "Eliminar", onDelete)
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
            Image(systemName: m.categoryIcon).font(.system(size: 20, weight: .bold))
                .foregroundStyle(K.inkDeep)
                .frame(width: 48, height: 48)
                .background(m.categoryColor, in: .rect(cornerRadius: 15))
            VStack(alignment: .leading, spacing: 2) {
                Text(m.title).font(.kuki(17)).foregroundStyle(K.ink).lineLimit(1)
                let date = m.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_CO")))
                let parts = [m.title == m.categoryName ? nil : m.categoryName, date,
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
