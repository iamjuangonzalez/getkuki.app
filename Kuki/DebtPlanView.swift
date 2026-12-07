import SwiftUI
import SwiftData

private let esCO = Locale(identifier: "es_CO")

/// Fecha legible a `months` meses de hoy: "agosto de 2027".
private func monthName(in months: Int) -> String {
    let d = Calendar.current.date(byAdding: .month, value: months, to: .now) ?? .now
    return d.formatted(.dateTime.month(.wide).year().locale(esCO))
}

private func plural(_ n: Int, _ one: String, _ many: String) -> String { n == 1 ? "1 \(one)" : "\(n) \(many)" }

extension Goal {
    /// La deuda como la entiende el motor: saldo que falta, tasa E.A. y cuota mensual.
    func engineDebt(_ movements: [Movement]) -> DebtEngine.Debt {
        DebtEngine.Debt(id: uid, balance: max(0, target - progress(movements)), ea: interestRate, minimumPayment: payment(movements))
    }
}

// MARK: - Plan de pago de todas las deudas

struct DebtPlanView: View {
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query private var movements: [Movement]
    @State private var extra: Int
    @State private var strategy: DebtEngine.Strategy = .avalanche
    @State private var editing: GoalDraft?
    @State private var simulating: Goal?
    @FocusState private var typing: Bool

    init(suggestedExtra: Int = 0) { _extra = State(initialValue: max(0, suggestedExtra)) }

    private var debts: [Goal] { goals.filter { $0.kind == .debt && $0.target - $0.progress(movements) > 0 } }
    /// Sin cuota no se puede proyectar; sin tasa se asume 0% y se avisa.
    private var incomplete: [Goal] { debts.filter { $0.payment(movements) <= 0 } }
    private var ready: [DebtEngine.Debt] { debts.filter { $0.payment(movements) > 0 }.map { $0.engineDebt(movements) } }

    var body: some View {
        let base = DebtEngine.plan(ready, extra: 0, strategy: strategy)
        let plan = DebtEngine.plan(ready, extra: extra, strategy: strategy)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "Plan de deudas")

                if debts.isEmpty {
                    Text("No tienes deudas pendientes 🎉").font(.kuki(17)).foregroundStyle(K.ink)
                } else {
                    if let plan { hero(plan, base: base) } else if !ready.isEmpty { stuckCard }
                    extraField
                    strategyPicker
                    if let plan { timeline(plan) }
                    if !incomplete.isEmpty { incompleteCard }
                    Text("Kuki calcula con el saldo que falta, la tasa E.A. y la cuota de cada deuda. Son cálculos, no asesoría financiera.")
                        .font(.kuki(12, .medium)).foregroundStyle(K.muted)
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(K.bg)
        .sheet(item: $editing) { GoalEditor(draft: $0) }
        .sheet(item: $simulating) { PrepaymentView(goal: $0) }
    }

    private func hero(_ plan: DebtEngine.Plan, base: DebtEngine.Plan?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Quedas libre de deudas en").font(.kuki(15, .bold)).opacity(0.75)
            Highlight(text: monthName(in: plan.months), color: K.yellow, tight: true)
                .font(.kuki(30, .black))
                .lineLimit(1).minimumScaleFactor(0.6)
            Text("\(plural(plan.months, "mes", "meses")) · \(plan.totalInterest.money) en intereses")
                .font(.kuki(14, .semibold)).opacity(0.8)
            if let base, extra > 0, base.months > plan.months {
                Text("Con \(extra.money) extra al mes terminas \(plural(base.months - plan.months, "mes", "meses")) antes y te ahorras \((base.totalInterest - plan.totalInterest).money) 🎉")
                    .font(.kuki(14, .bold))
                    .padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(K.inkDeep)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(K.mint, in: .rect(cornerRadius: 26))
    }

    private var stuckCard: some View {
        Text("Con las cuotas de hoy alguna deuda no baja: la cuota no alcanza para los intereses. Sube la cuota o agrega plata extra al mes.")
            .font(.kuki(14, .semibold)).foregroundStyle(K.inkDeep)
            .padding(16)
            .background(K.coral.opacity(0.35), in: .rect(cornerRadius: 20))
    }

    private var extraField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PLATA EXTRA AL MES").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
            HStack(spacing: 4) {
                Text(Currency.current.symbol).font(.kuki(20, .bold))
                MoneyField(value: $extra)
                    .keyboardType(.numberPad).font(.kuki(20, .heavy)).focused($typing)
            }
            .padding(14).kukiCard(radius: 18)
            // En pantallas angostas (o monedas con montos largos) la fila no cabe: se desliza en vez de empujar el margen
            ViewThatFits(in: .horizontal) {
                chips
                ScrollView(.horizontal, showsIndicators: false) { chips }.scrollClipDisabled()
            }
        }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            ForEach([0, 100_000, 200_000, 500_000], id: \.self) { v in
                Button { extra = v; typing = false } label: {
                    Text(v == 0 ? "Sin extra" : "+\(v.money)").font(.kuki(13, .bold)).lineLimit(1).fixedSize()
                        .foregroundStyle(extra == v ? K.onButton : K.ink)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(extra == v ? K.button : K.line, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var strategyPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            KukiSwitch(selection: $strategy, options: [(.avalanche, "Avalancha", "mountain.2.fill"), (.snowball, "Bola de nieve", "snowflake")])
            Text(strategy == .avalanche
                 ? "Primero la deuda con la tasa más alta. Es la que menos intereses te cobra en total."
                 : "Primero la deuda más pequeña. Pagas un poco más de intereses, pero terminas una deuda antes y eso motiva.")
                .font(.kuki(13, .medium)).foregroundStyle(K.muted)
        }
    }

    private func timeline(_ plan: DebtEngine.Plan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("EN ESTE ORDEN").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
            VStack(spacing: 0) {
                ForEach(Array(plan.order.enumerated()), id: \.element) { i, id in
                    if let g = debts.first(where: { $0.uid == id }) {
                        if i > 0 { RowDivider() }
                        Button { simulating = g } label: { row(g, step: i + 1, month: plan.payoffMonth[id] ?? 0) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .kukiCard()
            Text("Toca una deuda para simular un abono.").font(.kuki(12, .medium)).foregroundStyle(K.muted)
        }
    }

    private func row(_ g: Goal, step: Int, month: Int) -> some View {
        HStack(spacing: 12) {
            Text("\(step)").font(.kuki(15, .black)).foregroundStyle(step == 1 ? K.inkDeep : K.ink)
                .frame(width: 30, height: 30)
                .background(step == 1 ? K.yellow : K.line, in: .circle)
            Image(systemName: g.symbol).font(.system(size: 14, weight: .bold)).foregroundStyle(K.inkDeep)
                .frame(width: 34, height: 34).background(g.color, in: .rect(cornerRadius: 11))
            // Todo en una columna: el nombre y la fecha no compiten por el ancho en pantallas angostas
            VStack(alignment: .leading, spacing: 2) {
                Text(g.name).font(.kuki(16)).foregroundStyle(K.ink).lineLimit(2)
                Text("\((g.target - g.progress(movements)).money) · \(g.interestRate.formatted(.number.precision(.fractionLength(0...1))))% EA")
                    .font(.kuki(13, .medium)).foregroundStyle(K.muted).lineLimit(1).minimumScaleFactor(0.8)
                Text("En cero en \(monthName(in: month))").font(.kuki(13, .heavy)).foregroundStyle(K.ink).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .contentShape(.rect)
    }

    private var incompleteCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Faltan datos para incluir estas deudas").font(.kuki(15, .heavy)).foregroundStyle(K.ink)
            ForEach(incomplete) { g in
                Button { editing = GoalDraft(g) } label: {
                    HStack {
                        Text(g.name).font(.kuki(15, .bold)).foregroundStyle(K.ink)
                        Spacer()
                        Text("Agregar cuota").font(.kuki(13, .bold)).foregroundStyle(K.coral)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(K.muted)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(K.yellow.opacity(0.35), in: .rect(cornerRadius: 20))
    }
}

// MARK: - Simulador: ¿reducir plazo o reducir cuota?

struct PrepaymentView: View {
    let goal: Goal
    @Query private var movements: [Movement]
    @State private var extra = 0
    @FocusState private var typing: Bool

    var body: some View {
        let debt = goal.engineDebt(movements)
        let monthsLeft = DebtEngine.schedule(balance: debt.balance, ea: debt.ea, payment: debt.minimumPayment)?.months
        let result = DebtEngine.prepayment(balance: debt.balance, ea: debt.ea, payment: debt.minimumPayment, extra: extra)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "Simular abono")
                Text("\(goal.name) · faltan \(debt.balance.money)\(monthsLeft.map { " · \(plural($0, "cuota", "cuotas"))" } ?? "")")
                    .font(.kuki(15, .semibold)).foregroundStyle(K.muted)

                VStack(alignment: .leading, spacing: 8) {
                    Text("SI ABONAS HOY").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                    HStack(spacing: 4) {
                        Text(Currency.current.symbol).font(.kuki(28, .black))
                        MoneyField(value: $extra)
                            .keyboardType(.numberPad).font(.kuki(28, .black)).focused($typing)
                    }
                    .foregroundStyle(K.ink)
                    .padding(14).kukiCard(radius: 18)
                }

                if goal.payment(movements) <= 0 {
                    note("Agrega la cuota mensual de esta deuda para poder simular.")
                } else if monthsLeft == nil {
                    note("La cuota actual no alcanza para los intereses: la deuda no baja. Revisa la cuota o la tasa.")
                } else if let r = result {
                    VStack(spacing: 10) {
                        option(title: "Reducir plazo", best: r.termSavings >= r.installmentSavings,
                               lines: [("Cuota", r.currentPayment.money), ("Terminas", monthName(in: r.reduceTerm.months)),
                                       ("Meses menos", "\(r.monthsGained)")],
                               saving: r.termSavings)
                        option(title: "Reducir cuota", best: r.installmentSavings > r.termSavings,
                               lines: [("Cuota", r.newPayment.money), ("Terminas", monthName(in: r.reduceInstallment.months)),
                                       ("Te liberas", "\((r.currentPayment - r.newPayment).money)/mes")],
                               saving: r.installmentSavings)
                    }
                    Text("Reducir plazo casi siempre ahorra más intereses. Reducir cuota te deja más plata libre cada mes: úsalo si vas justo.")
                        .font(.kuki(13, .medium)).foregroundStyle(K.muted)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("EN LA APP DEL BANCO").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                        Text("1. Paga primero la cuota del mes.\n2. Haz el abono como un pago aparte, a capital.\n3. Elige «reducir plazo» (o «reducir cuota» si lo prefieres).\n4. Revisa que no te cobren la cuota dos veces.")
                            .font(.kuki(14, .semibold)).foregroundStyle(K.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).kukiCard()
                } else {
                    note("Escribe un abono menor al saldo para ver la comparación.")
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(K.bg)
        .onAppear { if extra == 0 { extra = min(max(debt.minimumPayment, 100_000), max(debt.balance / 2, 0)) } }
    }

    private func option(title: String, best: Bool, lines: [(String, String)], saving: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.kuki(15, .heavy))
                Spacer(minLength: 0)
                if best { Image(systemName: "star.fill").font(.system(size: 12, weight: .bold)).accessibilityLabel("Ahorra más") }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Ahorras").font(.kuki(12, .bold)).opacity(0.7)
                Text(saving.money).font(.kuki(20, .black)).lineLimit(1).minimumScaleFactor(0.6)
            }
            HStack(alignment: .top, spacing: 8) {
                ForEach(lines, id: \.0) { l in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(l.0).font(.kuki(11, .bold)).opacity(0.7)
                        Text(l.1).font(.kuki(13, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .foregroundStyle(best ? K.inkDeep : K.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(best ? K.mint : K.card, in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(best ? .clear : K.line, lineWidth: 1.5))
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.kuki(14, .semibold)).foregroundStyle(K.inkDeep)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(K.yellow.opacity(0.35), in: .rect(cornerRadius: 20))
    }
}

// MARK: - Simular una compra a cuotas

/// "¿Cuánto me cuesta si lo compro a N cuotas?": cuota, total, intereses y qué tanto pesa en lo que te sobra.
struct PurchaseSimView: View {
    /// Lo que se proyecta que sobre este mes (Planner); negativo si falta.
    let surplus: Int
    @Query private var goals: [Goal]
    @State private var price = 0
    @State private var months = 12
    @State private var rate: Double = 0
    @State private var buying: GoalDraft?
    @State private var showPro = false
    @State private var goalsBefore = 0
    @AppStorage("isPro", store: Store.defaults) private var isPro = false
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool

    private static let options = [1, 3, 6, 12, 24, 36]
    // ponytail: tasa típica de tarjeta en Colombia si la persona no tiene una tarjeta con tasa; la puede cambiar
    private static let typicalRate = 28.0
    /// La tarjeta con la tasa más alta, ignorando tasas mal escritas (más de 100% E.A.).
    private var card: Goal? { goals.filter { $0.type == .card && (0.1...100).contains($0.interestRate) }.max { $0.interestRate < $1.interestRate } }

    /// A 1 cuota las tarjetas en Colombia no cobran intereses.
    private func cost(_ n: Int) -> (payment: Int, total: Int, interest: Int) {
        guard n > 1 else { return (price, price, 0) }
        let p = DebtEngine.payment(principal: price, ea: rate, months: n)
        return (p, p * n, p * n - price)
    }

    var body: some View {
        let c = cost(months)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "Simular compra")

                VStack(alignment: .leading, spacing: 8) {
                    Text("¿CUÁNTO CUESTA?").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                    HStack(spacing: 4) {
                        Text(Currency.current.symbol).font(.kuki(28, .black))
                        MoneyField(value: $price)
                            .keyboardType(.numberPad).font(.kuki(28, .black)).focused($typing)
                    }
                    .foregroundStyle(K.ink)
                    .padding(14).kukiCard(radius: 18)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("TASA DE LA TARJETA (E.A.)").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                    HStack(spacing: 4) {
                        TextField("28", value: $rate.orEmpty, format: .number)
                            .keyboardType(.decimalPad).font(.kuki(17, .semibold))
                            .fixedSize()
                        Text("%").font(.kuki(17, .bold))
                        Spacer(minLength: 8)
                        Text(card.map { "La de \($0.name)" } ?? "Típica en Colombia: pon la tuya")
                            .font(.kuki(13, .semibold)).foregroundStyle(K.muted).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(K.ink)
                    .padding(14).kukiCard(radius: 18)
                }

                if price > 0 {
                    hero(c)
                    impact(c.payment)
                    compare
                    buyButton(c.payment)
                }
                Text("Kuki calcula con cuota fija y la tasa E.A. que pongas. Tu banco puede sumar seguros o cuota de manejo. Son cálculos, no asesoría financiera.")
                    .font(.kuki(12, .medium)).foregroundStyle(K.muted)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(K.bg)
        // Si guardó la deuda, también se cierra el simulador
        .sheet(item: $buying, onDismiss: { if goals.count > goalsBefore { dismiss() } }) { GoalEditor(draft: $0) }
        .sheet(isPresented: $showPro) { ProView() }
        .onAppear {
            if rate == 0 { rate = card?.interestRate ?? Self.typicalRate }
            typing = true
        }
    }

    private func hero(_ c: (payment: Int, total: Int, interest: Int)) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(months == 1 ? "Pagas de una" : "Pagarías al mes").font(.kuki(15, .bold)).opacity(0.75)
            Highlight(text: c.payment.money, color: K.yellow, tight: true)
                .font(.kuki(30, .black)).lineLimit(1).minimumScaleFactor(0.6)
            Text(months == 1 ? "A 1 cuota no pagas intereses 🎉"
                 : "\(plural(months, "cuota", "cuotas")) · en total \(c.total.money)")
                .font(.kuki(14, .semibold)).opacity(0.8)
            if c.interest > 0 {
                Text("\(c.interest.money) son intereses: el \(Int((Double(c.interest) / Double(price) * 100).rounded()))% de lo que cuesta")
                    .font(.kuki(14, .bold)).padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(K.inkDeep)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(K.mint, in: .rect(cornerRadius: 26))
    }

    private func impact(_ payment: Int) -> some View {
        let (text, color): (String, Color) =
            surplus <= 0 ? ("Este mes no te está sobrando plata: esta cuota sería más deuda encima.", K.coral.opacity(0.35))
            : payment > surplus ? ("La cuota es más de lo que te sobra al mes (\(surplus.money)). Mejor espera o ahorra para ella.", K.coral.opacity(0.35))
            : ("La cuota se lleva el \(Int((Double(payment) / Double(surplus) * 100).rounded()))% de lo que te sobra al mes (\(surplus.money)).", K.mintSoft.opacity(0.6))
        return Text(text)
            .font(.kuki(14, .semibold)).foregroundStyle(K.inkDeep)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(color, in: .rect(cornerRadius: 20))
    }

    /// Abre "Nueva deuda" ya llena con esta compra; la persona confirma nombre y día de pago.
    private func buyButton(_ payment: Int) -> some View {
        Button {
            guard isPro || Pro.counted(goals) < Pro.freeGoals else { showPro = true; return }
            var d = GoalDraft(kind: .debt, name: "Compra a \(plural(months, "cuota", "cuotas"))",
                              icon: Goal.DebtType.card.icon, hex: Goal.DebtType.card.hex)
            d.debtType = .card
            d.target = price
            d.monthlyPayment = payment
            d.interestRate = months == 1 ? 0 : rate
            goalsBefore = goals.count
            buying = d
        } label: {
            Text("Comprar así")
        }
        .buttonStyle(PrimaryButton())
        .accessibilityHint("Guarda esta compra como una deuda")
    }

    /// Todas las opciones de cuotas lado a lado; tocar una la elige.
    private var compare: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("COMPARA CUOTAS").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
            VStack(spacing: 0) {
                ForEach(Self.options, id: \.self) { n in
                    let c = cost(n)
                    Button { withAnimation(.snappy) { months = n } } label: {
                        HStack(spacing: 10) {
                            Text(plural(n, "cuota", "cuotas")).font(.kuki(15, .heavy)).foregroundStyle(K.ink)
                                .frame(width: 92, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(c.payment.money)\(n == 1 ? "" : "/mes")").font(.kuki(15, .bold)).foregroundStyle(K.ink)
                                Text(c.interest > 0 ? "+\(c.interest.money) de intereses" : "Sin intereses")
                                    .font(.kuki(12, .semibold)).foregroundStyle(c.interest > 0 ? K.muted : K.income)
                            }
                            .lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 4)
                            Image(systemName: months == n ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20, weight: .bold)).foregroundStyle(months == n ? K.ink : K.line)
                        }
                        .padding(.vertical, 12).padding(.horizontal, 14)
                        .background(months == n ? K.mintSoft.opacity(0.35) : .clear)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(months == n ? .isSelected : [])
                    if n != Self.options.last { Divider().overlay(K.line).padding(.horizontal, 14) }
                }
            }
            .kukiCard(radius: 20)
        }
    }
}
