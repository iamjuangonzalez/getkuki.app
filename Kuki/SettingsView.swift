import SwiftUI
import SwiftData
import StoreKit
import UserNotifications

struct SettingsView: View {
    @AppStorage("budget", store: Store.defaults) private var budget = 2_000_000
    @AppStorage("currency", store: Store.defaults) private var currency = Currency.COP.rawValue
    @AppStorage("appearance", store: Store.defaults) private var appearance = "system"
    @AppStorage("reminderOn", store: Store.defaults) private var reminderOn = true
    @AppStorage("reminderMinute", store: Store.defaults) private var reminderMinute = 21 * 60
    @AppStorage("budgetAlerts", store: Store.defaults) private var budgetAlerts = true
    @AppStorage("weeklySummary", store: Store.defaults) private var weekly = true
    @AppStorage("chargeAlerts", store: Store.defaults) private var chargeAlerts = true
    @AppStorage("isPro", store: Store.defaults) private var isPro = false
    @AppStorage("pet", store: Store.defaults) private var pet = Pet.pig.rawValue
    @Query private var movements: [Movement]

    @State private var showPro = false
    @State private var showMethods = false
    @State private var showCategories = false
    #if DEBUG
    @State private var showFixed = Demo.on && Demo.openFixed
    #else
    @State private var showFixed = false
    #endif
    @Query private var fixed: [FixedExpense]
    @State private var showDiagnostics = false
    @State private var methodCount = Store.paymentMethods.count
    @State private var guide: Guide?
    @State private var manageSubscription = false
    @State private var notificationsDenied = false
    @FocusState private var editingBudget: Bool
    @Environment(Auth.self) private var auth
    @Environment(\.modelContext) private var context
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Ajustes").font(.kuki(32, .black)).foregroundStyle(K.ink).padding(.top, 8)
                proCard
                petSection
                moneySection
                notificationsSection
                appearanceSection
                automationsSection
                accountSection
                if PurchaseDiagnostics.isTestBuild {
                    Button("Diagnóstico de compras (solo pruebas)") { showDiagnostics = true }
                        .font(.kuki(13, .semibold))
                        .foregroundStyle(K.muted)
                        .frame(maxWidth: .infinity)
                }
                Text("Kuki \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · Tus datos viven en tu iPhone 🐷")
                    .font(.kuki(12, .medium))
                    .foregroundStyle(K.muted)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(K.bg)
        .sheet(isPresented: $showPro) { ProView() }
        .sheet(isPresented: $showMethods, onDismiss: { methodCount = Store.paymentMethods.count }) { PaymentMethodsView() }
        .sheet(isPresented: $showCategories) { CategoriesView() }
        .sheet(isPresented: $showFixed) { FixedExpensesView() }
        .sheet(isPresented: $showDiagnostics) { PurchaseDiagnostics() }
        .sheet(item: $guide) { GuideView(guide: $0) }
        .manageSubscriptionsSheet(isPresented: $manageSubscription)
        .task {
            notificationsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
            await refreshPro()
        }
        .onChange(of: budget) { Store.didChange() }
        .onChange(of: currency) { Store.didChange() }
        .onChange(of: reminderOn) { Store.didChange() }
        .onChange(of: reminderMinute) { Store.didChange() }
        .onChange(of: weekly) { Reminder.scheduleWeekly() }
        .onChange(of: chargeAlerts) { Reminder.scheduleCharges(fixed) }
        .confirmationDialog("¿Cerrar sesión?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Cerrar sesión", role: .destructive) { auth.signOut() }
        } message: {
            Text("Tus movimientos se quedan en este iPhone y vuelves a verlos al entrar de nuevo.")
        }
        .confirmationDialog("¿Eliminar tu cuenta?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar cuenta y datos", role: .destructive) { auth.deleteAccount(context: context) }
        } message: {
            Text("Se borran todos tus movimientos, tu presupuesto y tus ajustes de este iPhone. No se puede deshacer. Si tienes Kuki PRO, cancela la suscripción en Ajustes de iOS.")
        }
    }

    private var accountSection: some View {
        SettingsSection(title: "Cuenta") {
            HStack(spacing: 14) {
                Text(String(auth.user?.name?.first ?? "K"))
                    .font(.kuki(18, .black))
                    .foregroundStyle(K.inkDeep)
                    .frame(width: 44, height: 44)
                    .background(K.mintSoft, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(auth.user?.name ?? "Tu cuenta").font(.kuki(16)).foregroundStyle(K.ink)
                    Text([auth.user?.email, providerName].compactMap { $0 }.joined(separator: " · "))
                        .font(.kuki(13, .medium))
                        .foregroundStyle(K.muted)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            RowDivider()
            Button { confirmSignOut = true } label: {
                SettingRow(icon: "rectangle.portrait.and.arrow.right", color: Category.home.color, title: "Cerrar sesión") { EmptyView() }
            }
            .buttonStyle(.plain)
            RowDivider()
            Button { confirmDelete = true } label: {
                SettingRow(icon: "trash.fill", color: K.coral, title: "Eliminar cuenta") { EmptyView() }
            }
            .buttonStyle(.plain)
        }
    }

    private var providerName: String? {
        switch auth.user?.provider {
        case "apple": "Apple"
        case "google": "Google"
        case "dev": "Desarrollo"
        default: nil
        }
    }

    // MARK: Secciones

    private var proCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(isPro ? "Eres Kuki PRO 🎉" : "Kuki PRO ✨").font(.kuki(22, .black))
                Spacer()
                Text(Pet.current.emoji).font(.system(size: 34))
            }
            Text(isPro ? "Gracias por apoyar a Kuki." : "Kuki ✨ sin límite, metas ilimitadas y todos los compañeros.")
                .font(.kuki(14, .semibold))
                .opacity(0.8)
            Button(isPro ? "Gestionar suscripción" : "Ver planes") {
                if isPro { manageSubscription = true } else { showPro = true }
            }
            .font(.kuki(16))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(K.inkDeep, in: .capsule)
        }
        .foregroundStyle(K.inkDeep)
        .padding(20)
        .background(K.mint, in: .rect(cornerRadius: 26))
    }

    private var petSection: some View {
        let level = Stats.level(records: movements.count).number
        return SettingsSection(title: "Tu Kuki", footer: isPro ? "Con PRO tienes todos los compañeros. 🎉" : "Sube de nivel anotando tus gastos, o hazte PRO, para desbloquear más compañeros.") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(Pet.allCases) { p in
                    let locked = !isPro && p.level > level
                    let selected = pet == p.rawValue
                    Button {
                        if !locked { withAnimation(.spring(duration: 0.3)) { pet = p.rawValue } }
                    } label: {
                        VStack(spacing: 4) {
                            Text(p.emoji)
                                .font(.system(size: 38))
                                .grayscale(locked ? 1 : 0)
                                .opacity(locked ? 0.35 : 1)
                                .scaleEffect(selected ? 1.12 : 1)
                            Text(locked ? "Nivel \(p.level)" : p.name)
                                .font(.kuki(12, locked ? .semibold : .bold))
                                .foregroundStyle(locked ? K.muted : K.ink)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(selected ? K.mintSoft.opacity(0.6) : K.bg, in: .rect(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(selected ? K.mint : .clear, lineWidth: 2))
                        .overlay(alignment: .topTrailing) {
                            if locked {
                                Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(K.muted).padding(8)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(locked ? "\(p.name), se desbloquea en nivel \(p.level)" : p.name)
                }
            }
            .padding(12)
        }
        .sensoryFeedback(.selection, trigger: pet)
        .onChange(of: pet) { Store.didChange() }
    }

    private var moneySection: some View {
        SettingsSection(title: "Dinero", footer: "¿Ingresos variables? Deja el presupuesto en 0 y Kuki usará lo que entre cada mes. Cambiar la moneda no convierte montos ya anotados.") {
            SettingRow(icon: "target", color: K.yellow, title: "Presupuesto mensual") {
                TextField("Monto", value: $budget, format: .number.locale(Currency.current.locale))
                    .keyboardType(.numberPad)
                    .focused($editingBudget)
                    .multilineTextAlignment(.trailing)
                    .font(.kuki(16, .heavy))
                    .foregroundStyle(K.ink)
                    .frame(maxWidth: 140)
                // El teclado numérico no trae tecla «Listo»: este check lo cierra
                if editingBudget {
                    Button { editingBudget = false } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(K.onButton)
                            .frame(width: 32, height: 32)
                            .background(K.button, in: .circle)
                    }
                    .accessibilityLabel("Listo")
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.snappy, value: editingBudget)
            RowDivider()
            SettingRow(icon: "dollarsign.circle.fill", color: Category.health.color, title: "Moneda") {
                Menu {
                    Picker("Moneda", selection: $currency) {
                        ForEach(Currency.allCases) { Text("\($0.name) (\($0.rawValue))").tag($0.rawValue) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text("\(Currency.current.symbol) \(currency)").font(.kuki(15, .heavy))
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(K.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(K.line, in: .capsule)
                }
            }
            RowDivider()
            Button { showFixed = true } label: {
                SettingRow(icon: "repeat", color: Category.subscriptions.color, title: "Gastos fijos") {
                    Text(fixed.isEmpty ? "Agregar" : "\(fixed.reduce(0) { $0 + $1.perMonth }.money)/mes")
                        .font(.kuki(14, .medium)).foregroundStyle(K.muted).lineLimit(1)
                    Chevron()
                }
            }
            .buttonStyle(.plain)
            RowDivider()
            Button { showCategories = true } label: {
                SettingRow(icon: "square.grid.2x2.fill", color: Category.fun.color, title: "Categorías") { Chevron() }
            }
            .buttonStyle(.plain)
            RowDivider()
            Button { showMethods = true } label: {
                SettingRow(icon: "creditcard.fill", color: Category.transport.color, title: "Medios de pago") {
                    Text(methodCount == 0 ? "Agregar" : "\(methodCount)").font(.kuki(14, .medium)).foregroundStyle(K.muted)
                    Chevron()
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var notificationsSection: some View {
        SettingsSection(title: "Notificaciones") {
            if notificationsDenied {
                Button {
                    openURL(URL(string: UIApplication.openNotificationSettingsURLString)!)
                } label: {
                    SettingRow(icon: "bell.slash.fill", color: K.coral, title: "Están apagadas · Activar") { Chevron() }
                }
                .buttonStyle(.plain)
                RowDivider()
            }
            SettingRow(icon: "bell.fill", color: K.yellow, title: "Recordatorio diario") {
                Toggle("Recordatorio diario", isOn: $reminderOn).labelsHidden().tint(K.mint)
            }
            if reminderOn {
                RowDivider()
                SettingRow(icon: "clock.fill", color: Category.home.color, title: "Hora del recordatorio") {
                    DatePicker("Hora", selection: reminderTime, displayedComponents: .hourAndMinute).labelsHidden()
                }
            }
            RowDivider()
            SettingRow(icon: "exclamationmark.triangle.fill", color: Category.subscriptions.color, title: "Alertas de presupuesto") {
                Toggle("Alertas de presupuesto", isOn: $budgetAlerts).labelsHidden().tint(K.mint)
            }
            RowDivider()
            SettingRow(icon: "repeat", color: Category.health.color, title: "Avisos de cobros") {
                Toggle("Avisos de cobros", isOn: $chargeAlerts).labelsHidden().tint(K.mint)
            }
            RowDivider()
            SettingRow(icon: "calendar", color: Category.transport.color, title: "Resumen semanal") {
                Toggle("Resumen semanal", isOn: $weekly).labelsHidden().tint(K.mint)
            }
        }
    }

    private var appearanceSection: some View {
        SettingsSection(title: "Apariencia") {
            HStack(spacing: 4) {
                ForEach([("system", "Sistema"), ("light", "Claro"), ("dark", "Oscuro")], id: \.0) { key, name in
                    Button { withAnimation(.spring(duration: 0.3)) { appearance = key } } label: {
                        Text(name)
                            .font(.kuki(15))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .contentShape(.capsule)
                            .foregroundStyle(appearance == key ? K.onButton : K.ink)
                            .background { if appearance == key { Capsule().fill(K.button) } }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            RowDivider()
            SettingRow(icon: "globe", color: Category.health.color, title: "Idioma") {
                // ponytail: solo español; agregar inglés con un String Catalog cuando haya usuarios que lo pidan
                Text("Español").font(.kuki(14, .medium)).foregroundStyle(K.muted)
            }
        }
    }

    private var automationsSection: some View {
        SettingsSection(title: "Automatizaciones", footer: "Para que Kuki anote solo, sin que tengas que acordarte.") {
            ForEach(Guide.all) { g in
                if g.id != Guide.all.first?.id { RowDivider() }
                Button { guide = g } label: {
                    SettingRow(icon: g.icon, color: g.color, title: g.title) { Chevron() }
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Ayudantes

    private var reminderTime: Binding<Date> {
        Binding(
            get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(reminderMinute) * 60) },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                reminderMinute = (c.hour ?? 21) * 60 + (c.minute ?? 0)
            }
        )
    }

    private func refreshPro() async { await Pro.refresh() }
}

// MARK: - Piezas de la pantalla

struct SettingsSection<Content: View>: View {
    let title: String
    var footer: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased()).font(.kuki(12, .heavy)).foregroundStyle(K.muted).padding(.leading, 6)
            VStack(spacing: 0) { content }.kukiCard()
            if let footer {
                Text(footer).font(.kuki(12, .medium)).foregroundStyle(K.muted).padding(.horizontal, 6).padding(.top, 2)
            }
        }
    }
}

struct SettingRow<Trailing: View>: View {
    let icon: String
    let color: Color
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(K.inkDeep)
                .frame(width: 34, height: 34)
                .background(color, in: .rect(cornerRadius: 11))
            Text(title).font(.kuki(16)).foregroundStyle(K.ink)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .contentShape(.rect)
    }
}

struct RowDivider: View {
    var body: some View { Rectangle().fill(K.line).frame(height: 1).padding(.leading, 64) }
}

struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(K.muted)
    }
}

struct SheetHeader: View {
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Text(title).font(.kuki(26, .black))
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
}

// MARK: - Medios de pago

struct PaymentMethodsView: View {
    @State private var methods = Store.paymentMethods
    @State private var newName = ""
    private let suggestions = ["Efectivo", "Nequi", "Daviplata", "Bancolombia", "Davivienda", "BBVA", "Nu", "Tarjeta de crédito"]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SheetHeader(title: "Medios de pago")
            Text("Elige con qué pagaste al anotar. Kuki también los reconoce en los SMS del banco y en Apple Pay si el nombre coincide.")
                .font(.kuki(14, .medium))
                .foregroundStyle(K.muted)

            if !methods.isEmpty {
                VStack(spacing: 0) {
                    ForEach(methods, id: \.self) { m in
                        if m != methods.first { RowDivider() }
                        SettingRow(icon: m == "Efectivo" ? "banknote.fill" : "creditcard.fill", color: Category.transport.color, title: m) {
                            Button { methods.removeAll { $0 == m } } label: {
                                Image(systemName: "trash").font(.system(size: 15, weight: .bold)).foregroundStyle(K.coral)
                            }
                            .accessibilityLabel("Eliminar \(m)")
                        }
                    }
                }
                .kukiCard()
            }

            HStack(spacing: 10) {
                TextField("Agregar otro…", text: $newName)
                    .font(.kuki(16, .semibold))
                    .foregroundStyle(K.ink)
                    .submitLabel(.done)
                    .onSubmit { add(newName) }
                Button { add(newName) } label: {
                    Image(systemName: "plus").font(.system(size: 16, weight: .bold)).foregroundStyle(K.onButton)
                        .frame(width: 36, height: 36).background(K.button, in: .circle)
                }
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Agregar")
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .kukiCard(radius: 22)

            let pending = suggestions.filter { s in !methods.contains { $0.lowercased() == s.lowercased() } }
            if !pending.isEmpty {
                Text("SUGERENCIAS").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                FlowChips(items: pending) { add($0) }
            }
            Spacer()
        }
        .padding(20)
        .background(K.bg)
        .onChange(of: methods) { Store.paymentMethods = methods }
    }

    private func add(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, !methods.contains(where: { $0.lowercased() == clean.lowercased() }) else { return }
        withAnimation { methods.append(clean) }
        newName = ""
    }
}

/// Chips que saltan de línea cuando no caben.
struct FlowChips: View {
    let items: [String]
    let onTap: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { item in
                Button { onTap(item) } label: {
                    Label(item, systemImage: "plus")
                        .font(.kuki(14))
                        .foregroundStyle(K.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(K.card, in: .capsule)
                        .overlay(Capsule().stroke(K.line, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0,
                      height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (items: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if extra > width, !current.items.isEmpty {
                rows.append(current)
                current = ([i], size.width, size.height)
            } else {
                current = (current.items + [i], extra, max(current.height, size.height))
            }
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}

// MARK: - Categorías

struct CategoriesView: View {
    @State private var customs = CustomCategory.all
    @State private var hidden = CustomCategory.hidden
    @State private var name = ""
    @State private var icon = CustomCategory.symbols[0]
    @State private var hex = CustomCategory.palette[5]
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "Categorías")

                Text("CREAR UNA").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: icon).font(.system(size: 20, weight: .bold))
                            .foregroundStyle(K.inkDeep)
                            .frame(width: 48, height: 48)
                            .background(Color(hex: hex), in: .rect(cornerRadius: 15))
                        TextField("Nombre, ej. Mascotas", text: $name)
                            .font(.kuki(17, .semibold))
                            .foregroundStyle(K.ink)
                            .focused($typing)
                            .submitLabel(.done)
                            .onSubmit(add)
                        Button(action: add) {
                            Image(systemName: "plus").font(.system(size: 16, weight: .bold)).foregroundStyle(K.onButton)
                                .frame(width: 40, height: 40).background(K.button, in: .circle)
                        }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
                        .accessibilityLabel("Crear categoría")
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 8) {
                        ForEach(CustomCategory.symbols, id: \.self) { s in
                            Button { icon = s } label: {
                                Image(systemName: s).font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(icon == s ? K.inkDeep : K.ink)
                                    .frame(width: 36, height: 36)
                                    .background(icon == s ? Color(hex: hex) : .clear, in: .rect(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(s)
                        }
                    }
                    RowDivider()
                    HStack {
                        ForEach(CustomCategory.palette, id: \.self) { h in
                            Button { hex = h } label: {
                                Circle().fill(Color(hex: h))
                                    .frame(width: 30, height: 30)
                                    .overlay(Circle().stroke(K.ink, lineWidth: hex == h ? 2.5 : 0).padding(-4))
                            }
                            .buttonStyle(.plain)
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("Color")
                            .accessibilityAddTraits(hex == h ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
                .padding(16)
                .kukiCard()

                if !customs.isEmpty {
                    Text("TUS CATEGORÍAS").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                    VStack(spacing: 0) {
                        ForEach(customs) { c in
                            if c != customs.first { RowDivider() }
                            HStack(spacing: 14) {
                                Image(systemName: c.symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(K.inkDeep)
                                    .frame(width: 34, height: 34).background(c.color, in: .rect(cornerRadius: 11))
                                Text(c.name).font(.kuki(16)).foregroundStyle(K.ink)
                                Spacer()
                                Button { withAnimation { customs.removeAll { $0 == c } } } label: {
                                    Image(systemName: "trash").font(.system(size: 15, weight: .bold)).foregroundStyle(K.coral)
                                }
                                .accessibilityLabel("Eliminar \(c.name)")
                            }
                            .padding(.horizontal, 16).padding(.vertical, 11)
                        }
                    }
                    .kukiCard()
                }

                Text("DE KUKI").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                VStack(spacing: 0) {
                    ForEach(Category.expenses, id: \.self) { c in
                        if c != Category.expenses.first { RowDivider() }
                        SettingRow(icon: c.icon, color: c.color, title: c.name) {
                            Toggle(c.name, isOn: Binding(
                                get: { !hidden.contains(c.rawValue) },
                                set: { show in if show { hidden.remove(c.rawValue) } else { hidden.insert(c.rawValue) } }
                            ))
                            .labelsHidden().tint(K.mint)
                            .disabled(c == .other) // siempre queda al menos una
                        }
                    }
                }
                .kukiCard()
                Text("Apaga las que no uses para que no aparezcan al anotar. Los gastos ya anotados no cambian.")
                    .font(.kuki(12, .medium)).foregroundStyle(K.muted)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(K.bg)
        .onChange(of: customs) { CustomCategory.all = customs }
        .onChange(of: hidden) { CustomCategory.hidden = hidden }
    }

    private func add() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, !customs.contains(where: { $0.name.lowercased() == clean.lowercased() }) else { return }
        withAnimation { customs.append(CustomCategory(name: String(clean.prefix(24)), icon: icon, hex: hex)) }
        name = ""
        typing = false
    }
}

// MARK: - Diagnóstico de compras (solo TestFlight / Xcode)

/// Muestra lo que Apple le responde a la app. No aparece en la versión de la App Store.
struct PurchaseDiagnostics: View {
    static var isTestBuild: Bool {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }

    @State private var lines: [String] = ["Cargando…"]
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeader(title: "Diagnóstico")
            ScrollView {
                Text(lines.joined(separator: "\n"))
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(K.ink)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .kukiCard(radius: 18)
            }
            HStack(spacing: 10) {
                Button("Restaurar compras") {
                    Task {
                        busy = true
                        var note = "Restaurar: OK"
                        do { try await AppStore.sync() } catch { note = "Restaurar: ERROR \(error.localizedDescription) (\(String(describing: error)))" }
                        await run()
                        lines.insert(note, at: 0)
                        busy = false
                    }
                }
                    .buttonStyle(PrimaryButton())
                Button { UIPasteboard.general.string = lines.joined(separator: "\n") } label: {
                    Image(systemName: "doc.on.doc").font(.system(size: 18, weight: .bold))
                        .foregroundStyle(K.onButton).frame(width: 60, height: 60).background(K.button, in: .circle)
                }
                .accessibilityLabel("Copiar")
            }
            .disabled(busy)
        }
        .padding(20)
        .background(K.bg)
        .task { await run() }
    }

    private func run() async {
        var out: [String] = []
        out.append("Recibo: \(Bundle.main.appStoreReceiptURL?.lastPathComponent ?? "ninguno")")
        out.append("País de la tienda: \(await Storefront.current?.countryCode ?? "?")")
        out.append("isPro guardado: \(Store.isPro)")
        out.append("")
        do {
            let products = try await Product.products(for: Pro.products)
            out.append("Productos que entrega Apple (\(products.count) de \(Pro.products.count)):")
            for p in products { out.append("  ✓ \(p.id) · \(p.displayPrice) · \(p.displayName)") }
            for id in Pro.products where !products.contains(where: { $0.id == id }) { out.append("  ✗ \(id) NO llegó") }
        } catch {
            out.append("Error cargando productos: \(error.localizedDescription)")
        }
        out.append("")
        out.append("currentEntitlements:")
        var any = false
        for await r in Transaction.currentEntitlements {
            any = true
            out.append("  " + describe(r))
        }
        if !any { out.append("  (vacío)") }
        out.append("")
        out.append("Última transacción por producto:")
        for id in Pro.products {
            if let r = await Transaction.latest(for: id) { out.append("  " + describe(r)) }
            else { out.append("  \(id): ninguna") }
        }
        out.append("")
        out.append("Estado de la suscripción (servidor de Apple):")
        if let product = try? await Product.products(for: Pro.products).first {
            do {
                let statuses = try await product.subscription?.status ?? []
                if statuses.isEmpty { out.append("  (sin estados)") }
                for s in statuses {
                    let state: String = switch s.state {
                    case .subscribed: "suscrito"
                    case .expired: "vencida"
                    case .inBillingRetryPeriod: "reintento de cobro"
                    case .inGracePeriod: "periodo de gracia"
                    case .revoked: "revocada"
                    default: "otro (\(s.state.rawValue))"
                    }
                    out.append("  estado: \(state)")
                    out.append("    " + describe(s.transaction))
                }
            } catch {
                out.append("  ERROR: \(error.localizedDescription)")
            }
        } else {
            out.append("  (no se pudo cargar ningún producto)")
        }
        var all = 0
        for await _ in Transaction.all { all += 1 }
        out.append("Transaction.all: \(all)")
        var unfinished = 0
        for await _ in Transaction.unfinished { unfinished += 1 }
        out.append("Transaction.unfinished: \(unfinished)")
        out.append("")
        out.append("Bundle: \(Bundle.main.bundleIdentifier ?? "?") · build \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?")")
        out.append("JWS para el servidor: \(await Pro.signedTransaction() == nil ? "NO" : "sí")")
        lines = out
    }

    private func describe(_ r: VerificationResult<StoreKit.Transaction>) -> String {
        switch r {
        case .verified(let t):
            let exp = t.expirationDate.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "sin fecha"
            return "✓ \(t.productID) · vence \(exp) · revocada: \(t.revocationDate != nil) · entorno: \(t.environment.rawValue)"
        case .unverified(let t, let e):
            return "⚠️ NO verificada \(t.productID): \(e.localizedDescription)"
        }
    }
}

// MARK: - Plan PRO

struct ProView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SubscriptionStoreView(productIDs: ["co.kuki.pro.yearly", "co.kuki.pro.monthly"]) {
            VStack(spacing: 14) {
                Text("🐷✨").font(.system(size: 64))
                Text("Kuki PRO").font(.kuki(34, .black))
                VStack(alignment: .leading, spacing: 12) {
                    benefit("sparkles", "Kuki ✨ sin límite (gratis: \(Pro.freeDailyMessages) mensajes al día)")
                    benefit("target", "Metas y deudas ilimitadas (gratis: \(Pro.freeGoals))")
                    benefit("pawprint.fill", "Todos los compañeros desde el primer día")
                    benefit("heart.fill", "Ayudas a que Kuki siga creciendo")
                }
            }
            .foregroundStyle(K.ink)
            .padding(24)
        }
        .subscriptionStoreControlStyle(.prominentPicker)
        .storeButton(.visible, for: .restorePurchases)
        .storeButton(.visible, for: .cancellation)
        .subscriptionStorePolicyDestination(url: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!, for: .termsOfService)
        .subscriptionStorePolicyDestination(url: URL(string: "https://getkuki.app/privacidad/")!, for: .privacyPolicy)
        .tint(K.button)
        .containerBackground(K.bg, for: .subscriptionStoreFullHeight)
        .onInAppPurchaseCompletion { _, result in
            if case .success(.success(let verification)) = result {
                Task {
                    await Pro.didPurchase(verification)
                    dismiss()
                }
            }
        }
    }

    private func benefit(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(K.inkDeep)
                .frame(width: 32, height: 32)
                .background(K.yellow, in: .rect(cornerRadius: 10))
            Text(text).font(.kuki(16, .semibold))
        }
    }
}

// MARK: - Guías de automatización

struct Guide: Identifiable {
    let id: String
    let icon: String
    let color: Color
    let title: String
    let steps: [String]
    var opensShortcuts = false

    static let all = [
        Guide(id: "applepay", icon: "wave.3.right.circle.fill", color: K.mintSoft, title: "Apple Pay automático", steps: [
            "Abre la app Atajos y ve a «Automatización».",
            "Toca «Nueva automatización» y elige «Transacción».",
            "Selecciona tus tarjetas y marca «Ejecutar inmediatamente».",
            "Agrega la acción «Registrar pago de Apple Pay» de Kuki.",
            "En Monto elige «Monto» y en Comercio elige «Comercio» de la transacción.",
        ], opensShortcuts: true),
        Guide(id: "sms", icon: "message.fill", color: Category.food.color, title: "SMS del banco", steps: [
            "En Atajos ve a «Automatización» → «Nueva» → «Mensaje».",
            "En «El mensaje contiene» escribe una palabra de tu banco, por ejemplo Compraste.",
            "Marca «Ejecutar inmediatamente».",
            "Agrega la acción «Registrar SMS del banco» y en Mensaje elige «Mensaje».",
            "Repite con Pagaste, Recibiste o Enviaste si tu banco las usa.",
        ], opensShortcuts: true),
        Guide(id: "action", icon: "button.programmable", color: Category.home.color, title: "Botón de Acción", steps: [
            "Abre Ajustes → «Botón de Acción».",
            "Desliza hasta «Controles» y toca «Elegir un control».",
            "Busca Kuki y elige «Agregar gasto».",
            "Mantén presionado el botón: Kuki se abre listo para anotar.",
        ]),
        Guide(id: "siri", icon: "mic.fill", color: Category.fun.color, title: "Siri", steps: [
            "Di «Oye Siri, anota un gasto en Kuki».",
            "Siri te pregunta cuánto y lo guarda sin abrir la app.",
            "También puedes decir «Anota un gasto de Comida en Kuki».",
        ]),
        Guide(id: "widget", icon: "square.grid.2x2.fill", color: Category.transport.color, title: "Widgets", steps: [
            "Mantén presionada la pantalla de inicio y toca «Editar» → «Agregar widget».",
            "Busca Kuki y elige el tamaño mediano para tener botones de gasto rápido.",
            "En la pantalla de bloqueo también puedes ver cuánto te queda.",
        ]),
    ]
}

struct GuideView: View {
    let guide: Guide
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SheetHeader(title: guide.title)
            ForEach(guide.steps.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(i + 1)")
                        .font(.kuki(15, .black))
                        .foregroundStyle(K.inkDeep)
                        .frame(width: 30, height: 30)
                        .background(K.yellow, in: .circle)
                    Text(guide.steps[i])
                        .font(.kuki(16, .medium))
                        .foregroundStyle(K.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if guide.opensShortcuts {
                Button("Abrir Atajos") { openURL(URL(string: "shortcuts://")!) }
                    .buttonStyle(PrimaryButton())
            }
        }
        .padding(20)
        .background(K.bg)
        .presentationDetents([.medium, .large])
    }
}
