import SwiftUI

/// Primera vez: hola → cómo te llamo → cómo conociste Kuki → tu moneda → cuánto tienes hoy → tu compañero. Después sigue el login.
/// Los permisos de avisos se piden al entrar a la app (RootView).
struct OnboardingView: View {
    let onFinish: () -> Void
    @AppStorage("nickname", store: Store.defaults) private var nickname = ""
    // ponytail: solo queda en el iPhone; mandarlo en /api/ping cuando se quiera ver en el admin
    @AppStorage("referral", store: Store.defaults) private var referral = ""
    @AppStorage("pet", store: Store.defaults) private var pet = Pet.pig.rawValue
    @AppStorage("currency", store: Store.defaults) private var currency = Currency.COP.rawValue
    @State private var step = 0
    @State private var balance = 0
    @State private var choosingCurrency = false
    @FocusState private var typing: Bool
    private let questions = 5 // nombre, cómo conociste Kuki, moneda, saldo, compañero

    private var name: String { nickname.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: 0) {
            if (1...questions).contains(step) { topBar }
            Group {
                switch step {
                case 0: welcome
                case 1: nameStep
                case 2: sourceStep
                case 3: currencyStep
                case 4: balanceStep
                default: companionStep
                }
            }
            .id(step)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            .frame(maxHeight: .infinity)
        }
        .padding(24)
        .background(K.bg)
        .sensoryFeedback(.selection, trigger: step)
    }

    private func next() {
        typing = false
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { step += 1 }
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            Button { withAnimation(.snappy) { step -= 1 } } label: {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold)).foregroundStyle(K.ink)
                    .frame(width: 44, height: 44).background(K.card, in: .circle)
                    .overlay(Circle().stroke(K.line, lineWidth: 1.5))
            }
            .accessibilityLabel("Atrás")
            ProgressView(value: Double(step) / Double(questions)).tint(K.mint)
                .animation(.spring, value: step)
        }
    }

    private func title(_ text: String, _ highlight: String) -> some View {
        VStack(spacing: 2) {
            Text(text).font(.kuki(30, .heavy)).foregroundStyle(K.ink)
            Highlight(text: highlight).font(.kuki(36, .black)).foregroundStyle(K.inkDeep)
        }
        .multilineTextAlignment(.center)
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            Spacer()
            Mascot(size: 170).padding(.bottom, 36)
            title("¡Hola, soy", "Kuki!")
            Text("Tu analista de bolsillo.").font(.kuki(18, .medium)).foregroundStyle(K.muted).padding(.top, 16)
            Spacer()
            Button("Empezar") { next() }.buttonStyle(PrimaryButton())
        }
    }

    private var nameStep: some View {
        VStack(spacing: 0) {
            title("¿Cómo te", "llamo?").padding(.top, 36)
            TextField("Tu nombre", text: $nickname)
                .font(.kuki(20, .semibold)).foregroundStyle(K.ink)
                .textContentType(.givenName).textInputAutocapitalization(.words).autocorrectionDisabled()
                .submitLabel(.next).focused($typing)
                .onSubmit { if !name.isEmpty { next() } }
                .onChange(of: nickname) { _, v in if v.count > 30 { nickname = String(v.prefix(30)) } }
                .padding(.horizontal, 20).frame(height: 60).kukiCard(radius: 20)
                .padding(.top, 32)
            Spacer()
            Button("Continuar") { next() }
                .buttonStyle(PrimaryButton()).disabled(name.isEmpty).opacity(name.isEmpty ? 0.5 : 1)
        }
        .onAppear { typing = true }
    }

    private static let sources: [(name: String, icon: String, hex: UInt)] = [
        ("Instagram", "camera.fill", 0xFFC2DD), ("TikTok", "music.note", 0xC9B6FF), ("Un amigo", "person.2.fill", 0xFFD43B),
        ("App Store", "apple.logo", 0x9CC3FF), ("Google", "magnifyingglass", 0x8BE5B6), ("Otro", "ellipsis", 0xE8DFD2),
    ]

    /// Se guardan separadas por coma, en el orden de la lista.
    private var picked: Set<String> { Set(referral.split(separator: ",").map(String.init)) }

    private func toggle(_ source: String) {
        var p = picked
        if !p.insert(source).inserted { p.remove(source) }
        referral = Self.sources.map(\.name).filter(p.contains).joined(separator: ",")
    }

    private var sourceStep: some View {
        VStack(spacing: 0) {
            Text("¡Un gusto, \(name)! 👋").font(.kuki(17, .bold)).foregroundStyle(K.muted).padding(.top, 36).padding(.bottom, 8)
            title("¿Cómo conociste", "Kuki?")
            Text("Puedes elegir varias.").font(.kuki(15, .medium)).foregroundStyle(K.muted).padding(.top, 12)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(Self.sources, id: \.name) { s in
                    let on = picked.contains(s.name)
                    Button { toggle(s.name) } label: {
                        HStack(spacing: 10) {
                            // El check va sobre el ícono: no le quita ancho al nombre en pantallas angostas
                            Image(systemName: on ? "checkmark" : s.icon).font(.system(size: 14, weight: .bold)).foregroundStyle(K.inkDeep)
                                .frame(width: 34, height: 34).background(on ? K.mint : Color(hex: s.hex), in: .circle)
                                .contentTransition(.symbolEffect(.replace))
                            Text(s.name).font(.kuki(16, .bold)).foregroundStyle(K.ink).lineLimit(1).minimumScaleFactor(0.85)
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .kukiCard(fill: on ? K.mint.opacity(0.3) : K.card, radius: 22)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.top, 28)
            Spacer()
            if picked.isEmpty {
                Button("Prefiero no decirlo") { next() }
                    .font(.kuki(16, .semibold)).foregroundStyle(K.muted).frame(height: 64)
            } else {
                Button("Continuar") { next() }.buttonStyle(PrimaryButton())
            }
        }
        .sensoryFeedback(.selection, trigger: referral)
    }

    private var currencyStep: some View {
        let c = Currency(rawValue: currency) ?? .COP
        return VStack(spacing: 0) {
            title("¿Cuál es tu", "moneda?").padding(.top, 36)
            Text("Puedes cambiarla después en Ajustes.").font(.kuki(15, .medium)).foregroundStyle(K.muted).padding(.top, 12)
            Button { choosingCurrency = true } label: {
                HStack(spacing: 10) {
                    Text(c.flag).font(.system(size: 26))
                    Text(c.name).font(.kuki(18, .heavy)).foregroundStyle(K.ink).lineLimit(1).minimumScaleFactor(0.7)
                    Text(c.rawValue).font(.kuki(13, .heavy)).foregroundStyle(K.inkDeep)
                        .padding(.horizontal, 8).padding(.vertical, 4).background(K.mint.opacity(0.35), in: .capsule)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(K.ink)
                }
                .padding(.horizontal, 20).frame(height: 58)
                .kukiCard(radius: 29)
            }
            .buttonStyle(.plain)
            .padding(.top, 32)
            .sheet(isPresented: $choosingCurrency) { CurrencyPicker(selection: $currency) }
            Text("ASÍ SE VERÁN TUS NÚMEROS").font(.kuki(12, .heavy)).foregroundStyle(K.muted).padding(.top, 32)
            Highlight(text: 1_234_500.money).font(.kuki(34, .black)).foregroundStyle(K.inkDeep)
                .contentTransition(.numericText()).padding(.top, 10)
                .id(currency)
            Spacer()
            Button("Continuar") { next() }.buttonStyle(PrimaryButton())
        }
        .sensoryFeedback(.selection, trigger: currency)
    }

    /// Opcional: lo que hay hoy en la cuenta principal. No es un ingreso (no cambia "Te quedan"); arranca "Tienes".
    private var balanceStep: some View {
        VStack(spacing: 0) {
            title("¿Cuánto tienes", "hoy?").padding(.top, 36)
            Text("Lo que hay en tu cuenta principal. Kuki le suma lo que te entra y le resta lo que gastas.")
                .font(.kuki(15, .medium)).foregroundStyle(K.muted).multilineTextAlignment(.center).padding(.top, 12)
            MoneyField(value: $balance)
                .font(.kuki(34, .black)).foregroundStyle(K.inkDeep).multilineTextAlignment(.center)
                .keyboardType(.numberPad).focused($typing)
                .padding(.horizontal, 20).frame(height: 76).kukiCard(radius: 24)
                .padding(.top, 32)
            Spacer()
            if balance > 0 {
                Button("Continuar") { saveBalance(balance) }.buttonStyle(PrimaryButton())
            } else {
                Button("Empezar en \(0.money)") { saveBalance(0) }
                    .font(.kuki(16, .semibold)).foregroundStyle(K.muted).frame(height: 64)
            }
        }
        .onAppear { typing = true }
    }

    private func saveBalance(_ amount: Int) {
        Store.defaults.set(amount, forKey: "startBalance")
        Store.defaults.set(Date.now.timeIntervalSince1970, forKey: "startBalanceAt")
        next()
    }

    private var companionStep: some View {
        VStack(spacing: 0) {
            title("Elige tu", "compañero").padding(.top, 36)
            Text("Desbloqueas más subiendo de nivel.").font(.kuki(15, .medium)).foregroundStyle(K.muted).padding(.top, 12)
            Spacer()
            Mascot(size: 150)
                .background(Circle().fill(K.mint).frame(width: 180, height: 180))
            Spacer()
            HStack(spacing: 12) {
                ForEach(Pet.allCases.filter { $0.level == 1 }) { p in
                    let on = pet == p.rawValue
                    Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { pet = p.rawValue } } label: {
                        VStack(spacing: 6) {
                            Text(p.emoji).font(.system(size: 40))
                            Text(p.name).font(.kuki(14, .bold)).foregroundStyle(K.ink)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .kukiCard(fill: on ? K.mint.opacity(0.3) : K.card, radius: 22)
                        .scaleEffect(on ? 1.06 : 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.bottom, 24)
            Button("Empezar") { onFinish() }.buttonStyle(PrimaryButton())
        }
        .sensoryFeedback(.impact(weight: .light), trigger: pet)
    }
}

/// Hoja para elegir la moneda principal: buscador por país, moneda o código.
struct CurrencyPicker: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private static func fold(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) }

    private var results: [Currency] {
        let q = Self.fold(query.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else { return Currency.allCases }
        return Currency.allCases.filter { Self.fold("\($0.country) \($0.name) \($0.rawValue)").contains(q) }
    }

    var body: some View {
        NavigationStack {
            List(results) { c in
                Button { selection = c.rawValue; dismiss() } label: {
                    HStack(spacing: 12) {
                        Text(c.flag).font(.system(size: 30))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.country).font(.kuki(16, .bold)).foregroundStyle(K.ink).lineLimit(1)
                            Text(c.name).font(.kuki(13, .medium)).foregroundStyle(K.muted).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Text(c.rawValue).font(.kuki(13, .heavy)).foregroundStyle(K.inkDeep)
                            .padding(.horizontal, 8).padding(.vertical, 4).background(K.mint.opacity(0.35), in: .capsule)
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(K.ink)
                            .opacity(selection == c.rawValue ? 1 : 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .listRowBackground(K.card)
                .accessibilityAddTraits(selection == c.rawValue ? .isSelected : [])
            }
            .scrollContentBackground(.hidden)
            .background(K.bg)
            .overlay { if results.isEmpty { ContentUnavailableView.search(text: query) } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Busca un país o moneda")
            .navigationTitle("Moneda principal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
    }
}

/// Al entrar con una cuenta: trae su copia. Si tiene datos, muestra qué se recuperó; si no, pasa directo a la app.
struct RestoreView: View {
    let name: String?
    let onDone: () -> Void
    @AppStorage("nickname", store: Store.defaults) private var nickname = ""
    @State private var items: [String] = []
    @State private var done = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shownName: String {
        let n = nickname.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? (name ?? "") : n
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Mascot(size: 150).padding(.bottom, 32)
            Text(items.isEmpty ? "Buscando tus datos…" : shownName.isEmpty ? "Trayendo tus datos…" : "Trayendo tus datos, \(shownName)…")
                .font(.kuki(28, .heavy)).foregroundStyle(K.ink).multilineTextAlignment(.center)
                .contentTransition(.opacity)
            if items.isEmpty {
                ProgressView().tint(K.ink).padding(.top, 28)
            }
            VStack(alignment: .leading, spacing: 16) {
                ForEach(items.indices, id: \.self) { i in
                    HStack(spacing: 12) {
                        Image(systemName: i < done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 24, weight: .bold)).foregroundStyle(i < done ? K.mint : K.line)
                            .contentTransition(.symbolEffect(.replace))
                        Text(items[i]).font(.kuki(16, .semibold)).foregroundStyle(i < done ? K.ink : K.muted)
                    }
                }
            }
            .padding(.top, 28)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(K.bg)
        .task {
            let s = await CloudBackup.restore()
            CloudBackup.removeDuplicates(Store.container.mainContext)
            Task { await CloudBackup.upload() }
            guard let s, s.movements.count + s.goals.count + s.fixed.count > 0 else { onDone(); return }
            withAnimation { items = Self.lines(s) }
            for i in 1...items.count {
                try? await Task.sleep(for: .seconds(reduceMotion ? 0.2 : 0.6))
                withAnimation(.spring) { done = i }
            }
            try? await Task.sleep(for: .seconds(0.8))
            onDone()
        }
        .sensoryFeedback(.success, trigger: done)
    }

    static func lines(_ s: CloudBackup.Snapshot) -> [String] {
        func count(_ n: Int, _ one: String, _ many: String) -> String? { n == 0 ? nil : "\(n) \(n == 1 ? one : many)" }
        return [count(s.movements.count, "movimiento", "movimientos"),
                count(s.goals.count, "meta o deuda", "metas y deudas"),
                count(s.fixed.count, "gasto fijo", "gastos fijos"),
                s.prefs == nil ? nil : "Tus ajustes"].compactMap { $0 }
    }
}
