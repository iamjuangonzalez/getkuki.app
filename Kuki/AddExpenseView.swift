import SwiftUI
import SwiftData

struct AddExpenseView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Namespace private var ns

    @State private var digits: String // lo que se ha tecleado, sin formato
    @State private var isIncome: Bool
    @State private var category: Category
    @State private var custom: CustomCategory?
    private let customs = CustomCategory.all
    private let visible = Category.expenses.filter { !CustomCategory.hidden.contains($0.rawValue) }
    @State private var note: String

    /// `prefill`: lo que entendió Kuki de la voz o del recibo; la persona lo revisa y guarda.
    init(prefill: AddPrefill = AddPrefill()) {
        var amount = prefill.amount
        #if DEBUG
        if Demo.on && amount == 0 { amount = 18_000 }
        #endif
        _digits = State(initialValue: amount > 0 ? String(min(amount, 9_999_999_999)) : "")
        _isIncome = State(initialValue: prefill.isIncome)
        _category = State(initialValue: prefill.category.flatMap { Category.expenses.contains($0) ? $0 : nil } ?? .food)
        _note = State(initialValue: prefill.title)
    }
    @FocusState private var writingNote: Bool
    @State private var method = Store.defaults.string(forKey: "lastPaymentMethod") ?? ""
    private let methods = Store.paymentMethods

    private var amount: Int { Int(digits) ?? 0 }
    /// iPhone 14 Pro y menores: teclas y espacios más bajos para que el título no se salga por arriba
    private let compact = UIScreen.main.bounds.height < 900
    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "000", "0", "⌫"]

    var body: some View {
        VStack(spacing: compact ? 12 : 18) {
            header
            typePicker

            Highlight(text: amount.money, color: isIncome ? K.mintSoft : K.yellow)
                .font(.kuki(44, .black))
                .foregroundStyle(K.inkDeep)
                .contentTransition(.numericText())
                .animation(.snappy, value: digits)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)

            if !isIncome { categories }
            if !methods.isEmpty { paymentMethods }

            TextField(isIncome ? "¿De dónde vino? (opcional)" : "¿En qué fue? (opcional)", text: $note)
                .font(.kuki(17, .semibold))
                .foregroundStyle(K.ink)
                .submitLabel(.done)
                .focused($writingNote)
                .padding(16)
                .kukiCard(radius: 20)

            Spacer(minLength: 0)
            // Mientras escribes la nota, el teclado del sistema reemplaza al numérico: así nada se mueve
            if !writingNote {
                keypad
                Button("Guardar") { save() }
                    .buttonStyle(PrimaryButton())
                    .disabled(amount == 0)
                    .opacity(amount == 0 ? 0.4 : 1)
            }
        }
        .animation(.snappy, value: writingNote)
        .padding(20)
        .background(K.bg)
        .sensoryFeedback(.impact(weight: .light), trigger: digits)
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

    private var typePicker: some View {
        HStack(spacing: 4) {
            ForEach([false, true], id: \.self) { income in
                Button {
                    withAnimation(.spring(duration: 0.3)) { isIncome = income }
                } label: {
                    Text(income ? "Ingreso" : "Gasto")
                        .font(.kuki(16))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .contentShape(.capsule)
                        .foregroundStyle(isIncome == income ? K.onButton : K.ink)
                        .background {
                            if isIncome == income {
                                Capsule().fill(K.button).matchedGeometryEffect(id: "type", in: ns)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .kukiCard(radius: 30)
    }

    private var categories: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(visible, id: \.self) { c in
                    chip(selected: custom == nil && category == c, color: c.color, name: c.name) {
                        Image(systemName: c.icon).font(.system(size: 14, weight: .bold))
                    } action: { category = c; custom = nil }
                }
                ForEach(customs) { c in
                    chip(selected: custom == c, color: c.color, name: c.name) {
                        Image(systemName: c.symbol).font(.system(size: 14, weight: .bold))
                    } action: { custom = c; category = .other }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
        }
        .padding(.horizontal, -20)
        .onAppear { if !visible.contains(category), let first = visible.first { category = first } }
        .sensoryFeedback(.selection, trigger: custom?.id ?? category.rawValue)
    }

    private var paymentMethods: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(methods, id: \.self) { m in
                    let selected = method == m
                    Button { method = selected ? "" : m } label: {
                        Label(m, systemImage: m == "Efectivo" ? "banknote.fill" : "creditcard.fill")
                            .font(.kuki(14))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .foregroundStyle(selected ? K.onButton : K.ink)
                            .background(selected ? K.button : K.card, in: .capsule)
                            .overlay(Capsule().stroke(selected ? K.button : K.line, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -20)
    }

    private func chip<Icon: View>(selected: Bool, color: Color, name: String,
                                  @ViewBuilder icon: () -> Icon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                icon()
                    .foregroundStyle(K.inkDeep)
                    .frame(width: 30, height: 30)
                    .background(color, in: .rect(cornerRadius: 10))
                Text(name).font(.kuki(15))
            }
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .padding(.vertical, 6)
            .foregroundStyle(selected ? K.onButton : K.ink)
            .background(selected ? K.button : K.card, in: .capsule)
            .overlay(Capsule().stroke(selected ? K.button : K.line, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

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
    }

    private func press(_ k: String) {
        if k == "⌫" { digits = String(digits.dropLast()); return }
        if digits.isEmpty && k.hasPrefix("0") { return } // sin ceros a la izquierda
        if digits.count + k.count > 10 { return }        // tope: 9.999.999.999
        digits += k
    }

    private func save() {
        let c: Category = isIncome ? .income : category
        let own = isIncome ? nil : custom
        let title = note.trimmingCharacters(in: .whitespaces)
        context.insert(Movement(title: title.isEmpty ? (own?.name ?? c.name) : title,
                                category: c,
                                amount: isIncome ? amount : -amount,
                                paymentMethod: methods.contains(method) ? method : "",
                                customCategory: own?.id ?? ""))
        Store.defaults.set(method, forKey: "lastPaymentMethod")
        try? context.save()
        Store.didChange(recordedToday: true)
        dismiss()
    }
}

#Preview {
    AddExpenseView().modelContainer(for: Movement.self, inMemory: true)
}
