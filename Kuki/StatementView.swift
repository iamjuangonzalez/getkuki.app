import SwiftUI
import SwiftData

/// Lee el extracto con IA y muestra lo encontrado para que la persona revise y elija qué guardar.
struct StatementReviewView: View {
    let text: String
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var movements: [Movement]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @AppStorage("isPro", store: Store.defaults) private var isPro = false

    @State private var result: StatementResult?
    @State private var error: String?
    @State private var rows: [StatementImport.Row] = []
    @State private var debt: GoalDraft?
    @State private var addDebt = true
    @State private var showPro = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: "Tu extracto")
                if let error {
                    errorCard(error)
                } else if let result {
                    content(result)
                } else {
                    reading
                }
            }
            .padding(20)
        }
        .background(K.bg)
        .safeAreaInset(edge: .bottom) { if result != nil && error == nil { saveBar } }
        .task { await load() }
        .sheet(isPresented: $showPro) { ProView() }
    }

    private func load() async {
        guard result == nil else { return }
        do {
            let r = try await StatementReader.read(text: text)
            rows = StatementImport.rows(r, existing: movements)
            debt = StatementImport.proposedDebt(r)
            withAnimation(.snappy) { result = r }
        } catch let e as StatementError {
            withAnimation { error = e.errorDescription }
        } catch {
            withAnimation { self.error = StatementError.server(0).errorDescription }
        }
    }

    // MARK: Estados

    private var reading: some View {
        VStack(spacing: 16) {
            Mascot(size: 110)
            ProgressView().tint(K.ink)
            Text("Kuki está leyendo tu extracto…").font(.kuki(18, .heavy)).foregroundStyle(K.ink)
            Text("Tu nombre, dirección y números de cuenta ya se quitaron en tu iPhone.")
                .font(.kuki(14, .medium)).foregroundStyle(K.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message).font(.kuki(16, .semibold)).foregroundStyle(K.inkDeep)
            if message.contains("PRO") {
                Button("Ver Kuki PRO") { showPro = true }.buttonStyle(PrimaryButton())
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(K.yellow.opacity(0.4), in: .rect(cornerRadius: 20))
    }

    // MARK: Resultado

    @ViewBuilder private func content(_ r: StatementResult) -> some View {
        summaryCard(r)
        let warnings = StatementCheck.warnings(r)
        if !warnings.isEmpty {
            note(icon: "exclamationmark.triangle.fill", color: K.yellow.opacity(0.45),
                 title: "Revisa antes de guardar", lines: warnings)
        }
        let expensive = StatementCheck.expensiveInstallments(r)
        if !expensive.isEmpty {
            note(icon: "flame.fill", color: K.coral.opacity(0.3), title: "Compras que te están saliendo caras",
                 lines: expensive.map { e in
                     "\(StatementImport.cleanTitle(e.item.description)): \(Int(e.item.original_amount ?? 0).money) a \(e.item.total_installments ?? 0) cuotas. Te faltan unos \(e.extraInterest.money) en intereses; abonarle pronto te los ahorra."
                 })
        }
        if let late = r.summary.late_interest, late > 0 {
            note(icon: "clock.badge.exclamationmark.fill", color: K.coral.opacity(0.3), title: "Te cobraron intereses de mora",
                 lines: ["\(Int(late).money) este periodo. Pagar antes de la fecha límite los evita y cuida tu historial."])
        }
        if !r.installments.isEmpty { installments(r.installments) }
        if let debt { debtCard(debt) }
        if !rows.isEmpty { movementsList }
        Text("Lo leyó una IA: revisa los montos antes de guardar. Kuki no guarda el extracto ni lo envía a nadie más.")
            .font(.kuki(12, .medium)).foregroundStyle(K.muted)
    }

    private func summaryCard(_ r: StatementResult) -> some View {
        let s = r.summary
        let type: String = switch r.document_type {
        case .credit_card: "Tarjeta de crédito"
        case .savings_account: "Cuenta de ahorros"
        case .checking_account: "Cuenta corriente"
        case .loan: "Crédito"
        case .other: "Extracto"
        }
        var items: [(String, String)] = []
        func add(_ label: String, _ v: Double?) { if let v { items.append((label, Int(v.rounded()).money)) } }
        if r.document_type == .credit_card || r.document_type == .loan {
            add("Deuda total", s.current_balance ?? s.total_payment)
            add("Pago mínimo", s.minimum_payment)
            if let d = s.payment_due_date { items.append(("Pagar antes de", StatementImport.date(d, fallback: .now).formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_CO"))))) }
            if let rate = s.purchase_rate_ea { items.append(("Tasa compras", "\(rate.formatted(.number.precision(.fractionLength(0...2))))% E.A.")) }
            add("Intereses del periodo", s.interest_charged)
            add("Cuota de manejo y cargos", s.fees)
        } else {
            add("Saldo anterior", s.previous_balance)
            add("Entró", s.total_credits)
            add("Salió", s.total_debits)
            add("Saldo actual", s.current_balance)
        }
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text([r.bank, type].compactMap { $0 }.joined(separator: " · ") + (s.product_last4.map { " ****\($0.suffix(4))" } ?? ""))
                    .font(.kuki(18, .heavy)).foregroundStyle(K.ink)
                if let a = r.period_start, let b = r.period_end {
                    Text("\(shortDate(a)) – \(shortDate(b))").font(.kuki(13, .medium)).foregroundStyle(K.muted)
                }
            }
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 12) {
                ForEach(items, id: \.0) { item in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.0).font(.kuki(12, .bold)).foregroundStyle(K.muted)
                        Text(item.1).font(.kuki(16, .heavy)).foregroundStyle(K.ink).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kukiCard()
    }

    private func installments(_ list: [StatementResult.Installment]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("COMPRAS A CUOTAS").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
            VStack(spacing: 0) {
                ForEach(list) { i in
                    if i.id != list.first?.id { RowDivider().padding(.leading, -48) }
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(StatementImport.cleanTitle(i.description)).font(.kuki(15, .bold)).foregroundStyle(K.ink)
                            Text([i.current_installment.flatMap { c in i.total_installments.map { "Cuota \(c) de \($0)" } },
                                  i.rate_ea.map { "\($0.formatted(.number.precision(.fractionLength(0...2))))% E.A." },
                                  i.installment_amount.map { "\(Int($0).money)/mes" }].compactMap { $0 }.joined(separator: " · "))
                                .font(.kuki(12, .medium)).foregroundStyle(K.muted)
                        }
                        Spacer(minLength: 6)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("Falta").font(.kuki(11, .bold)).foregroundStyle(K.muted)
                            Text(Int(i.pending_balance ?? 0).money).font(.kuki(15, .heavy)).foregroundStyle(K.ink)
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 11)
                }
            }
            .kukiCard()
        }
    }

    private func debtCard(_ d: GoalDraft) -> some View {
        let existing = existingDebt(d)
        let blocked = existing == nil && !isPro && Pro.counted(goals) >= Pro.freeGoals
        return VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $addDebt) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(existing == nil ? "Agregar a mis deudas" : "Actualizar «\(existing!.name)»").font(.kuki(16, .heavy)).foregroundStyle(K.ink)
                    Text("\(d.name): debes \(d.target.money) · cuota \(d.monthlyPayment.money)\(d.interestRate > 0 ? " · \(d.interestRate.formatted(.number.precision(.fractionLength(0...2))))% E.A." : "")")
                        .font(.kuki(13, .medium)).foregroundStyle(K.muted)
                }
            }
            .tint(K.mint)
            .disabled(blocked)
            if blocked {
                Button("El plan gratis incluye \(Pro.freeGoals) metas o deudas. Ver Kuki PRO") { showPro = true }
                    .font(.kuki(13, .bold)).foregroundStyle(K.inkDeep)
            }
        }
        .padding(16)
        .kukiCard()
        .onAppear { if blocked { addDebt = false } }
    }

    private var movementsList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("MOVIMIENTOS").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                Spacer()
                Button(rows.allSatisfy(\.selected) ? "Quitar todos" : "Marcar todos") {
                    let all = !rows.allSatisfy(\.selected)
                    for i in rows.indices { rows[i].selected = all && !rows[i].duplicate }
                }
                .font(.kuki(13, .bold)).foregroundStyle(K.ink)
            }
            VStack(spacing: 0) {
                ForEach($rows) { $row in
                    if row.id != rows.first?.id { RowDivider().padding(.leading, -48) }
                    Button { row.selected.toggle() } label: {
                        HStack(spacing: 12) {
                            Image(systemName: row.selected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20, weight: .semibold)).foregroundStyle(row.selected ? K.mint : K.line)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(row.title).font(.kuki(15, .bold)).foregroundStyle(K.ink).lineLimit(1)
                                Text([row.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_CO"))), tag(row)]
                                    .compactMap { $0 }.joined(separator: " · "))
                                    .font(.kuki(12, .medium)).foregroundStyle(row.duplicate ? K.coral : K.muted).lineLimit(1)
                            }
                            Spacer(minLength: 6)
                            Text(row.line.kind == .income ? "+" + Int(row.line.amount).money : "-" + Int(row.line.amount).money)
                                .font(.kuki(15, .heavy)).foregroundStyle(row.line.kind == .income ? K.income : K.ink)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .kukiCard()
        }
    }

    private func tag(_ row: StatementImport.Row) -> String? {
        if row.duplicate { return "Ya estaba anotado" }
        switch row.line.kind {
        case .payment: return "Pago a tarjeta o crédito"
        case .transfer: return "Entre tus cuentas"
        case .fee: return "Cargo del banco"
        case .income: return "Ingreso"
        case .expense: return row.category.name
        }
    }

    private var saveBar: some View {
        let count = rows.filter(\.selected).count
        let withDebt = debt != nil && addDebt
        let label = [count > 0 ? "\(count) \(count == 1 ? "movimiento" : "movimientos")" : nil, withDebt ? "la deuda" : nil]
            .compactMap { $0 }.joined(separator: " y ")
        return Button(label.isEmpty ? "Nada para guardar" : "Guardar \(label)") { save() }
            .buttonStyle(PrimaryButton())
            .disabled(label.isEmpty)
            .opacity(label.isEmpty ? 0.4 : 1)
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(K.bg)
    }

    // MARK: Guardar

    /// La deuda que ya existe para el mismo producto (mismos últimos 4) o con el mismo nombre.
    private func existingDebt(_ d: GoalDraft) -> Goal? {
        let last4 = d.name.split(separator: "*").last.map(String.init) ?? ""
        return goals.first { $0.kind == .debt && ((!last4.isEmpty && last4.count == 4 && $0.name.hasSuffix(last4)) || $0.name == d.name) }
    }

    private func save() {
        let card = Store.method(last4: result?.summary.product_last4)?.label ?? ""
        for row in rows where row.selected {
            let amount = Int(row.line.amount.rounded())
            context.insert(Movement(title: row.title, category: row.category,
                                    amount: row.line.kind == .income ? amount : -amount,
                                    date: row.date, source: "statement", paymentMethod: card))
        }
        if let d = debt, addDebt {
            let g = existingDebt(d) ?? {
                let new = Goal(kind: .debt, name: d.name, emoji: "💳", target: d.target)
                context.insert(new)
                return new
            }()
            // Saldo nuevo: lo que dice el banco hoy, contando los abonos ya registrados en Kuki
            g.target = d.target + g.progress(movements) - g.initial
            g.initial = 0
            g.monthlyPayment = d.monthlyPayment
            if d.interestRate > 0 { g.interestRate = d.interestRate }
            if d.paymentDay > 0 { g.paymentDay = d.paymentDay }
            g.debtType = d.debtType?.rawValue ?? g.debtType
            if g.icon.isEmpty { g.icon = d.icon; g.hex = d.hex }
            // La tarjeta con esos últimos 4 queda enlazada a esta deuda: sus compras nuevas la suben
            if var m = Store.method(last4: result?.summary.product_last4), m.kind == .credit, m.debtID.isEmpty {
                m.debtID = g.uid
                Store.methods = Store.methods.map { $0.id == m.id ? m : $0 }
            }
        }
        try? context.save()
        Store.didChange()
        dismiss()
    }

    private func note(icon: String, color: Color, title: String, lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.kuki(15, .heavy)).foregroundStyle(K.inkDeep)
            ForEach(lines, id: \.self) { Text($0).font(.kuki(13, .semibold)).foregroundStyle(K.inkDeep).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color, in: .rect(cornerRadius: 20))
    }

    private func shortDate(_ s: String) -> String {
        StatementImport.date(s, fallback: .now).formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es_CO")))
    }
}
