import SwiftUI
import SwiftData

/// Nuevo gasto / ingreso. Al abrir: monto y teclado (anotar un tinto toma 2 toques).
/// Al tocar un detalle el teclado se esconde y aparecen Categoría, Medio de pago, Fecha y Nota.
struct AddExpenseView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var digits: String // lo que se ha tecleado, sin formato
    @State private var isIncome: Bool
    @State private var category: Category
    @State private var custom: CustomCategory?
    @State private var pickedCategory = false   // si la persona eligió, Kuki ya no sugiere por la nota
    @State private var note: String
    @State private var date = Date.now
    @State private var keypadOpen: Bool
    @State private var sheet: Sheet?
    @FocusState private var writingNote: Bool
    @State private var method = Store.defaults.string(forKey: "lastPaymentMethod") ?? PaymentMethod.main?.label ?? ""
    @State private var methods = Store.paymentMethods
    @State private var installments = 1
    @State private var people = 1 // > 1: gasto dividido
    private let visible = Category.expenses.filter { !CustomCategory.hidden.contains($0.rawValue) }

    enum Sheet: String, Identifiable { case category, method, date; var id: String { rawValue } }

    /// `prefill`: lo que entendió Kuki de la voz o del recibo; la persona lo revisa y guarda.
    init(prefill: AddPrefill = AddPrefill()) {
        var amount = prefill.amount
        #if DEBUG
        if Demo.on && amount == 0 { amount = 18_000 }
        #endif
        _digits = State(initialValue: amount > 0 ? String(min(amount, 9_999_999_999)) : "")
        _isIncome = State(initialValue: prefill.isIncome)
        _category = State(initialValue: prefill.category.flatMap { Category.expenses.contains($0) ? $0 : nil } ?? .food)
        _pickedCategory = State(initialValue: prefill.category != nil)
        _note = State(initialValue: prefill.title)
        // Si ya viene el monto (voz, recibo), se muestran los detalles para revisarlos
        _keypadOpen = State(initialValue: prefill.amount == 0)
    }

    private var amount: Int { Int(digits) ?? 0 }
    /// iPhone 14 Pro y menores: teclas y espacios más bajos
    private let compact = UIScreen.main.bounds.height < 900
    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "000", "0", "⌫"]

    var body: some View {
        VStack(spacing: compact ? 12 : 16) {
            header
            KukiSwitch(selection: $isIncome, options: [(false, "Gasto", "arrow.up.right"), (true, "Ingreso", "arrow.down.left")])

            Button { withAnimation(.snappy) { writingNote = false; keypadOpen = true } } label: {
                Highlight(text: amount.money, color: isIncome ? K.mintSoft : K.yellow)
                    .font(.kuki(44, .black))
                    .foregroundStyle(K.inkDeep)
                    .lineLimit(1).minimumScaleFactor(0.5) // hasta 9.999.999.999 en pantallas angostas
                    .contentTransition(.numericText())
                    .animation(.snappy, value: digits)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, compact ? 2 : 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Monto \(amount.money). Toca para cambiarlo")

            if keypadOpen {
                summary.tourTarget(.category)
                Spacer(minLength: 0)
                keypad.tourTarget(.amount)
            } else {
                details
                Spacer(minLength: 0)
            }
            if !writingNote {
                Button("Guardar") { save() }
                    .buttonStyle(PrimaryButton())
                    .disabled(amount == 0)
                    .opacity(amount == 0 ? 0.4 : 1)
                    .tourTarget(.save)
            }
        }
        .animation(.snappy, value: keypadOpen)
        .animation(.snappy, value: writingNote)
        .padding(20)
        .background(K.bg)
        .sensoryFeedback(.impact(weight: .light), trigger: digits)
        .onChange(of: note) { suggestCategory() }
        .tourOverlay([.amount, .category, .save], canNext: Tour.shared.step == .category || (Tour.shared.step == .amount && amount > 0))
        .onDisappear { if [.amount, .category, .save].contains(Tour.shared.step) { Tour.shared.step = .plus } } // cerró sin guardar: vuelve al +
        .sheet(item: $sheet) { s in
            switch s {
            case .category:
                CategoryPickerSheet(category: $category, custom: $custom) { pickedCategory = true }
                    .presentationDetents([.medium, .large])
            case .method:
                MethodPickerSheet(methods: methods, selected: $method)
                    .presentationDetents([.medium, .large])
                    .onDisappear { methods = Store.paymentMethods }
            case .date:
                DatePickerSheet(date: $date)
                    .presentationDetents([.large])
            }
        }
    }

    private var header: some View {
        HStack {
            Text(isIncome ? "Nuevo ingreso" : "Nuevo gasto").font(.kuki(26, .black))
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 40, height: 40)
                    .background(K.card, in: .circle)
                    .overlay(Circle().stroke(K.line, lineWidth: 1.5))
            }
            .accessibilityLabel("Cerrar")
        }
        .foregroundStyle(K.ink)
    }

    // MARK: Con teclado: resumen de una línea

    private var summary: some View {
        Button { withAnimation(.snappy) { keypadOpen = false } } label: {
            HStack(spacing: 8) {
                if !isIncome {
                    categoryIcon(size: 30)
                    Text(categoryName).font(.kuki(15, .bold)).foregroundStyle(K.ink).lineLimit(1)
                }
                Text([isIncome ? "Ingreso" : nil, method.isEmpty ? nil : method, dayText].compactMap { $0 }.joined(separator: " · "))
                    .font(.kuki(14, .semibold)).foregroundStyle(K.muted).lineLimit(1)
                Spacer(minLength: 4)
                Text("Detalles").font(.kuki(13, .bold)).foregroundStyle(K.ink)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(K.ink)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .kukiCard(radius: 20)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ver detalles: \(isIncome ? "ingreso" : categoryName), \(dayText)")
    }

    // MARK: Sin teclado: filas de detalles

    private var details: some View {
        VStack(spacing: 0) {
            if !isIncome {
                row("Categoría") { sheet = .category } value: {
                    HStack(spacing: 8) {
                        categoryIcon(size: 28)
                        Text(categoryName).font(.kuki(16, .bold)).foregroundStyle(K.ink).lineLimit(1)
                    }
                }
                RowDivider().padding(.leading, -48)
            }
            row("Medio de pago") { sheet = .method } value: {
                Text(method.isEmpty ? (methods.isEmpty ? "Agregar" : "Ninguno") : method)
                    .font(.kuki(16, .bold)).foregroundStyle(method.isEmpty ? K.muted : K.ink).lineLimit(1)
            }
            RowDivider().padding(.leading, -48)
            if onCard {
                installmentsRow
                RowDivider().padding(.leading, -48)
            }
            if !isIncome {
                SplitRow(people: $people, total: amount)
                RowDivider().padding(.leading, -48)
            }
            row("Fecha") { sheet = .date } value: {
                Text(dayText).font(.kuki(16, .bold)).foregroundStyle(K.ink)
            }
            RowDivider().padding(.leading, -48)
            HStack(spacing: 12) {
                Text("Nota").font(.kuki(15, .semibold)).foregroundStyle(K.muted)
                TextField(isIncome ? "¿De dónde vino?" : "¿En qué fue?", text: $note)
                    .font(.kuki(16, .bold)).foregroundStyle(K.ink)
                    .multilineTextAlignment(.trailing)
                    .submitLabel(.done)
                    .focused($writingNote)
            }
            .padding(.horizontal, 16).padding(.vertical, 15)
        }
        .kukiCard(radius: 22)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// Gasto con tarjeta de crédito: se puede diferir a cuotas (si está enlazada, sube su deuda en Metas).
    private var onCard: Bool { !isIncome && PaymentMethod.isCredit(label: method) }

    private var installmentsRow: some View {
        Menu {
            Picker("Cuotas", selection: $installments) {
                ForEach(PaymentMethod.installmentChoices, id: \.self) { Text($0 == 1 ? "1 cuota" : "\($0) cuotas").tag($0) }
            }
        } label: {
            HStack(spacing: 12) {
                Text("Cuotas").font(.kuki(15, .semibold)).foregroundStyle(K.muted)
                Spacer(minLength: 8)
                Text(installments == 1 ? "1 cuota" : "\(installments) cuotas").font(.kuki(16, .bold)).foregroundStyle(K.ink)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(K.muted)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func row<V: View>(_ label: String, action: @escaping () -> Void, @ViewBuilder value: () -> V) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(label).font(.kuki(15, .semibold)).foregroundStyle(K.muted)
                Spacer(minLength: 8)
                value()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(K.muted)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func categoryIcon(size: CGFloat) -> some View {
        Image(systemName: custom?.symbol ?? category.icon)
            .font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(K.inkDeep)
            .frame(width: size, height: size)
            .background(custom?.color ?? category.color, in: .rect(cornerRadius: size * 0.32))
    }

    private var categoryName: String { custom?.name ?? category.name }

    private var dayText: String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Hoy" }
        if cal.isDateInYesterday(date) { return "Ayer" }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_CO")))
    }

    // MARK: Teclado

    private var keypad: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(keys, id: \.self) { k in
                Button { press(k) } label: {
                    Group {
                        if k == "⌫" { Image(systemName: "delete.left.fill") } else { Text(k) }
                    }
                    .font(.kuki(26))
                    .foregroundStyle(K.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: compact ? 50 : 58)
                    .contentShape(.rect)
                }
                .buttonStyle(KeyStyle())
                .accessibilityLabel(k == "⌫" ? "Borrar" : k)
            }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func press(_ k: String) {
        if k == "⌫" { digits = String(digits.dropLast()); return }
        if digits.isEmpty && k.hasPrefix("0") { return } // sin ceros a la izquierda
        if digits.count + k.count > 10 { return }        // tope: 9.999.999.999
        digits += k
    }

    /// "almuerzo" → Comida, "uber" → Transporte, mientras la persona no haya elegido una categoría.
    private func suggestCategory() {
        guard !pickedCategory, !isIncome, let c = QuickParse.category(for: note), visible.contains(c) else { return }
        withAnimation(.snappy) { category = c; custom = nil }
    }

    private func save() {
        let c: Category = isIncome ? .income : category
        let own = isIncome ? nil : custom
        let title = note.trimmingCharacters(in: .whitespaces)
        let cal = Calendar.current
        // Fecha elegida con la hora actual (si es otro día), para que quede ordenado
        let when = cal.isDateInToday(date) ? Date.now
            : cal.date(bySettingHour: cal.component(.hour, from: .now), minute: cal.component(.minute, from: .now), second: 0, of: date) ?? date
        let m = Movement(title: title.isEmpty ? (own?.name ?? c.name) : title,
                         category: c,
                         amount: isIncome ? amount : -amount,
                         date: when,
                         paymentMethod: methods.contains(method) ? method : "",
                         customCategory: own?.id ?? "")
        m.chargedDebtID = PaymentMethod.debtFor(label: m.paymentMethod, amount: m.amount)
        if onCard { m.installments = installments }
        if !isIncome { m.owed = Split.owed(amount, people: people) }
        context.insert(m)
        Store.defaults.set(method, forKey: "lastPaymentMethod")
        try? context.save()
        Store.didChange(recordedToday: cal.isDateInToday(when))
        if [.amount, .category, .save].contains(Tour.shared.step) { Tour.shared.step = .done }
        dismiss()
    }
}

// MARK: - Hojas de selección

/// Todas las categorías en grilla grande (las de Kuki y las propias) y acceso a crear una nueva.
struct CategoryPickerSheet: View {
    @Binding var category: Category
    @Binding var custom: CustomCategory?
    let onPick: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var customs = CustomCategory.all
    @State private var creating = false
    private let visible = Category.expenses.filter { !CustomCategory.hidden.contains($0.rawValue) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: "Categoría")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 14) {
                    ForEach(visible, id: \.self) { c in
                        cell(icon: c.icon, color: c.color, name: c.name, selected: custom == nil && category == c) {
                            category = c; custom = nil
                        }
                    }
                    ForEach(customs) { c in
                        cell(icon: c.symbol, color: c.color, name: c.name, selected: custom == c) {
                            custom = c; category = .other
                        }
                    }
                    Button { creating = true } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(K.ink)
                                .frame(width: 56, height: 56)
                                .overlay(RoundedRectangle(cornerRadius: 18).stroke(K.line, style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
                            Text("Nueva").font(.kuki(12, .bold)).foregroundStyle(K.ink)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .background(K.bg)
        .sheet(isPresented: $creating, onDismiss: { customs = CustomCategory.all }) { CategoriesView() }
    }

    private func cell(icon: String, color: Color, name: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            onPick()
            dismiss()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 22, weight: .bold)).foregroundStyle(K.inkDeep)
                    .frame(width: 56, height: 56)
                    .background(color, in: .rect(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(K.ink, lineWidth: selected ? 3 : 0).padding(-4))
                Text(name).font(.kuki(12, .bold)).foregroundStyle(K.ink).lineLimit(2).multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Medios de pago guardados, en lista. Sin medios: lleva a crearlos.
struct MethodPickerSheet: View {
    let methods: [String]
    @Binding var selected: String
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var list = Store.methods

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeader(title: "Medio de pago")
            ScrollView {
                VStack(spacing: 0) {
                    option("Ninguno", icon: "minus.circle", color: K.line, detail: nil, value: "")
                    ForEach(list) { m in
                        RowDivider()
                        option(m.label, icon: m.kind.icon, color: m.color, detail: m.kind.name == m.name ? nil : m.kind.name, value: m.label)
                    }
                }
                .kukiCard()
                Button { editing = true } label: {
                    Label(list.isEmpty ? "Agregar medios de pago" : "Editar medios de pago", systemImage: "pencil")
                        .font(.kuki(15, .bold)).foregroundStyle(K.ink)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(20)
        .background(K.bg)
        .sheet(isPresented: $editing, onDismiss: { list = Store.methods }) { PaymentMethodsView() }
    }

    private func option(_ title: String, icon: String, color: Color, detail: String?, value: String) -> some View {
        Button { selected = value; dismiss() } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(K.inkDeep)
                    .frame(width: 34, height: 34).background(color, in: .rect(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.kuki(16, .bold)).foregroundStyle(K.ink)
                    if let detail { Text(detail).font(.kuki(12, .semibold)).foregroundStyle(K.muted) }
                }
                Spacer()
                if selected == value { Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(K.mint) }
            }
            .padding(.horizontal, 16).padding(.vertical, 11)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Fecha del movimiento: Hoy, Ayer o cualquier día anterior.
struct DatePickerSheet: View {
    @Binding var date: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeader(title: "Fecha")
            HStack(spacing: 10) {
                quick("Hoy", .now)
                quick("Ayer", Calendar.current.date(byAdding: .day, value: -1, to: .now)!)
                quick("Anteayer", Calendar.current.date(byAdding: .day, value: -2, to: .now)!)
            }
            DatePicker("Fecha", selection: $date, in: ...Date.now, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(K.mint)
                .environment(\.locale, Locale(identifier: "es_CO"))
                .padding(8)
                .kukiCard()
            Button("Listo") { dismiss() }.buttonStyle(PrimaryButton())
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(K.bg)
    }

    private func quick(_ title: String, _ day: Date) -> some View {
        let on = Calendar.current.isDate(date, inSameDayAs: day)
        return Button { date = day; dismiss() } label: {
            Text(title).font(.kuki(15, .bold))
                .foregroundStyle(on ? K.onButton : K.ink)
                .frame(maxWidth: .infinity).padding(.vertical, 11)
                .background(on ? K.button : K.card, in: .capsule)
                .overlay(Capsule().stroke(on ? .clear : K.line, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    AddExpenseView().modelContainer(for: Movement.self, inMemory: true)
}
