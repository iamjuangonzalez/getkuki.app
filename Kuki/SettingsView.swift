import SwiftUI
import SwiftData
import StoreKit
import UserNotifications
import LocalAuthentication
import UniformTypeIdentifiers

struct SettingsView: View {
    @AppStorage("currency", store: Store.defaults) private var currency = Currency.COP.rawValue
    @State private var choosingCurrency = false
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
    @State private var showExport = false
    @State private var methodCount = Store.paymentMethods.count
    @State private var guide: Guide?
    @State private var manageSubscription = false
    @State private var notificationsDenied = false
    @Environment(Auth.self) private var auth
    @Environment(\.modelContext) private var context
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var confirmErase = false
    @State private var showLogin = false
    @AppStorage("faceIDLock", store: Store.defaults) private var faceIDLock = false
    @State private var importResult: String?
    @AppStorage(CloudBackup.atKey, store: Store.defaults) private var backupAt = 0.0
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
                dataSection
                aboutSection
                accountSection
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
        .sheet(isPresented: $showExport) { ExportSheet() }
        .sheet(isPresented: Binding(get: { showLogin && auth.isGuest }, set: { showLogin = $0 })) { LoginView(allowGuest: false) }
        .sheet(item: $guide) { g in
            if g.id == "applepay" { ApplePayGuide() } else { GuideView(guide: g) }
        }
        .manageSubscriptionsSheet(isPresented: $manageSubscription)
        .task {
            notificationsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
            await refreshPro()
        }
        .alert(importResult ?? "", isPresented: Binding(get: { importResult != nil }, set: { if !$0 { importResult = nil } })) { Button("OK") {} }
        .onChange(of: faceIDLock) { _, on in
            guard on else { return }
            // Confirmar que Face ID (o el código) funciona antes de bloquear la app con él
            Task {
                let ok = (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Para bloquear Kuki con Face ID")) ?? false
                if !ok { faceIDLock = false }
            }
        }
        .onChange(of: currency) { Store.didChange() }
        .onChange(of: reminderOn) { Store.didChange() }
        .onChange(of: reminderMinute) { Store.didChange() }
        .onChange(of: weekly) { Reminder.scheduleWeekly() }
        .onChange(of: chargeAlerts) { Reminder.scheduleCharges() }
        .kukiConfirm(isPresented: $confirmSignOut, icon: "rectangle.portrait.and.arrow.right", title: "¿Cerrar sesión?",
                     message: "Tus movimientos se quedan en este iPhone y vuelves a verlos al entrar de nuevo.",
                     confirm: "Cerrar sesión", destructive: false, height: 340) { auth.signOut() }
        .kukiConfirm(isPresented: $confirmErase, icon: "eraser.fill", title: "¿Borrar todos tus datos?",
                     message: auth.isGuest
                        ? "Se borran todos tus movimientos, categorías, cuentas, gastos fijos, metas y deudas de este iPhone y tu iCloud. Esta acción no se puede deshacer."
                        : "Se borran todos tus movimientos, categorías, cuentas, gastos fijos, metas y deudas de este iPhone, tu iCloud y la copia en la nube. Tu cuenta sigue abierta. Esta acción no se puede deshacer.",
                     confirm: "Borrar todo", height: 400) { auth.eraseData(context: context) }
        .kukiConfirm(isPresented: $confirmDelete, icon: "trash.fill", title: "¿Eliminar tu cuenta?",
                     message: "Se borran todos tus movimientos, metas, deudas y ajustes de este iPhone, tu iCloud y la copia en la nube. No se puede deshacer. Si tienes Kuki PRO, cancela la suscripción en Ajustes de iOS.",
                     confirm: "Eliminar cuenta y datos", height: 400) { auth.deleteAccount(context: context) }
    }

    @ViewBuilder private var accountSection: some View {
        SettingsSection(title: "Cuenta") {
            HStack(spacing: 14) {
                Text(String((auth.isGuest ? nil : auth.user?.name?.first) ?? "K"))
                    .font(.kuki(18, .black))
                    .foregroundStyle(K.inkDeep)
                    .frame(width: 44, height: 44)
                    .background(K.mintSoft, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(auth.isGuest ? "Sin cuenta" : auth.user?.name ?? "Tu cuenta").font(.kuki(16)).foregroundStyle(K.ink)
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
            if auth.isGuest {
                Button { showLogin = true } label: {
                    SettingRow(icon: "person.crop.circle.badge.plus", color: K.mintSoft, title: "Crear cuenta") { EmptyView() }
                }
                .buttonStyle(.plain)
            } else {
                Button { confirmSignOut = true } label: {
                    SettingRow(icon: "rectangle.portrait.and.arrow.right", color: Category.home.color, title: "Cerrar sesión") { EmptyView() }
                }
                .buttonStyle(.plain)
            }
            RowDivider()
            Button { confirmErase = true } label: {
                SettingRow(icon: "eraser.fill", color: K.coral, title: "Borrar todos mis datos") { EmptyView() }
            }
            .buttonStyle(.plain)
            if !auth.isGuest {
                RowDivider()
                Button { confirmDelete = true } label: {
                    SettingRow(icon: "trash.fill", color: K.coral, title: "Eliminar cuenta") { EmptyView() }
                }
                .buttonStyle(.plain)
            }
        }
        cloudNote
    }

    /// Debajo de la cuenta: dónde están los datos.
    private var cloudNote: some View {
        VStack(spacing: 4) {
            Image(systemName: auth.isGuest ? "icloud.fill" : "checkmark.icloud.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(K.income)
            Text(auth.isGuest ? "Tus datos están en tu iPhone y tu iCloud" : "Tus datos están en la nube")
                .font(.kuki(14))
                .foregroundStyle(K.ink)
            Text(auth.isGuest ? "Crea una cuenta para recuperarlos en cualquier celular."
                 : backupAt > 0 ? "Última copia \(Date(timeIntervalSince1970: backupAt).formatted(.relative(presentation: .named)))"
                 : "Cifrados. Los recuperas al entrar con tu cuenta en otro celular.")
                .font(.kuki(12, .medium))
                .foregroundStyle(K.muted)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
    }

    private var providerName: String? {
        switch auth.user?.provider {
        case "apple": "Apple"
        case "google": "Google"
        case "dev", "guest": "Solo en este iPhone"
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
        SettingsSection(title: "Dinero", footer: "«Te quedan» es lo que te entró este mes menos lo que gastaste. Cambiar la moneda no convierte montos ya anotados.") {
            SettingRow(icon: "dollarsign.circle.fill", color: Category.health.color, title: "Moneda") {
                Button { choosingCurrency = true } label: {
                    HStack(spacing: 6) {
                        Text("\(Currency.current.flag) \(currency)").font(.kuki(15, .heavy))
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(K.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(K.line, in: .capsule)
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $choosingCurrency) { CurrencyPicker(selection: $currency) }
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
            SettingRow(icon: "exclamationmark.triangle.fill", color: Category.subscriptions.color, title: "Alertas de gasto") {
                Toggle("Alertas de gasto", isOn: $budgetAlerts).labelsHidden().tint(K.mint)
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

    private var dataSection: some View {
        SettingsSection(title: "Seguridad y datos", footer: "Exporta una copia de Kuki para pasarla a otro iPhone, o tus movimientos en Excel o .csv (PRO). Importar solo agrega lo que falta; nunca borra nada.") {
            SettingRow(icon: "faceid", color: Category.transport.color, title: "Bloquear con Face ID") {
                Toggle("Bloquear con Face ID", isOn: $faceIDLock).labelsHidden().tint(K.mint)
            }
            RowDivider()
            Button { showExport = true } label: {
                SettingRow(icon: "square.and.arrow.up", color: Category.income.color, title: "Exportar datos") { Chevron() }
            }
            .buttonStyle(.plain)
            RowDivider()
            Button {
                DataExport.pick { url in importResult = DataExport.importBackup(url, into: context) }
            } label: {
                SettingRow(icon: "square.and.arrow.down", color: Category.health.color, title: "Importar copia") { Chevron() }
            }
            .buttonStyle(.plain)
        }
    }

    private var aboutSection: some View {
        SettingsSection(title: "Acerca de") {
            Link(destination: URL(string: "https://getkuki.app/terminos/")!) {
                SettingRow(icon: "doc.text.fill", color: Category.fun.color, title: "Términos de uso") { Chevron() }
            }
            RowDivider()
            Link(destination: URL(string: "https://getkuki.app/privacidad/")!) {
                SettingRow(icon: "hand.raised.fill", color: Category.transport.color, title: "Política de privacidad") { Chevron() }
            }
            RowDivider()
            Link(destination: URL(string: "mailto:soporte@getkuki.app")!) {
                SettingRow(icon: "envelope.fill", color: Category.food.color, title: "Escríbenos") { Chevron() }
            }
            RowDivider()
            SettingRow(icon: "info.circle.fill", color: K.mintSoft, title: "Versión") {
                let info = Bundle.main.infoDictionary
                Text("\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))")
                    .font(.kuki(14, .medium)).foregroundStyle(K.muted)
            }
        }
        .tint(K.ink)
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
                    SettingRow(icon: g.icon, color: g.color, title: g.title) {
                        if g.id == "applepay" && movements.contains(where: { $0.source == "applepay" }) {
                            Text("Activo").font(.kuki(13, .bold)).foregroundStyle(K.inkDeep)
                                .padding(.horizontal, 10).padding(.vertical, 4).background(K.mintSoft, in: .capsule)
                        }
                        Chevron()
                    }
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

/// Tope mensual de una categoría: monto grande, lo que sueles gastar como guía, y guardar o quitar.
struct LimitSheet: View {
    struct Edit: Identifiable { let key, name, icon: String; let color: Color; var id: String { key } }
    let edit: Edit
    @Binding var limit: Int?
    @Environment(\.dismiss) private var dismiss
    @Query private var movements: [Movement]
    @State private var amount = 0
    @FocusState private var focused: Bool

    /// Promedio de los últimos 3 meses completos en esta categoría (0 si no hay historia).
    private var usual: Int {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .month, for: .now)!.start
        let from = cal.date(byAdding: .month, value: -3, to: start)!
        let items = movements.filter { $0.categoryKey == edit.key && $0.date >= from && $0.date < start }
        let months = Set(items.map { cal.component(.month, from: $0.date) }).count
        return months == 0 ? 0 : items.reduce(0) { $0 + $1.spent } / months
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(title: "Tope mensual")
            HStack(spacing: 12) {
                Image(systemName: edit.icon).font(.system(size: 17, weight: .bold)).foregroundStyle(K.inkDeep)
                    .frame(width: 44, height: 44).background(edit.color, in: .rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text(edit.name).font(.kuki(17, .heavy)).foregroundStyle(K.ink)
                    Text("Lo máximo que quieres gastar al mes. Te avisamos al 80% y al 100%.")
                        .font(.kuki(13, .medium)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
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
            if usual > 0 {
                Button { amount = usual } label: {
                    Label("Sueles gastar \(usual.money) al mes. Usar ese", systemImage: "sparkles")
                        .font(.kuki(14, .bold)).foregroundStyle(K.inkDeep)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(K.mintSoft, in: .capsule)
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Button("Guardar tope") { limit = amount; dismiss() }
                .buttonStyle(PrimaryButton())
                .disabled(amount <= 0)
                .opacity(amount <= 0 ? 0.4 : 1)
            if limit != nil {
                Button("Quitar tope") { limit = nil; dismiss() }
                    .font(.kuki(15, .bold)).foregroundStyle(K.coral)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(20)
        .background(K.bg)
        .onAppear { amount = limit ?? 0; focused = true }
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
    @State private var methods = Store.methods
    @State private var editing: PaymentMethod?
    private let suggestions: [(String, PaymentMethod.Kind)] = [("Nequi", .wallet), ("Daviplata", .wallet),
        ("Débito Bancolombia", .debit), ("Débito Davivienda", .debit), ("Visa", .credit), ("Mastercard", .credit), ("Nu", .credit)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "Medios de pago")
                Text("Con los últimos 4 dígitos, Kuki reconoce la tarjeta en Apple Pay.")
                    .font(.kuki(14, .medium)).foregroundStyle(K.muted)

                if !methods.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(methods) { m in
                            if m.id != methods.first?.id { RowDivider() }
                            Button { editing = m } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: m.kind.icon).font(.system(size: 15, weight: .bold)).foregroundStyle(K.inkDeep)
                                        .frame(width: 34, height: 34).background(m.color, in: .rect(cornerRadius: 11))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(m.label).font(.kuki(16)).foregroundStyle(K.ink)
                                        let main = m.id == PaymentMethod.main?.id
                                        if main || m.kind.name != m.name {
                                            Text(main ? "\(m.kind.name) · Cuenta principal" : m.kind.name).font(.kuki(12, .semibold)).foregroundStyle(K.muted)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(K.muted)
                                }
                                .padding(.horizontal, 16).padding(.vertical, 11)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .kukiCard()
                }

                Button { editing = PaymentMethod(name: "", kind: .debit) } label: {
                    Label("Agregar medio de pago", systemImage: "plus")
                        .font(.kuki(16, .bold)).foregroundStyle(K.onButton)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(K.button, in: .capsule)
                }
                .buttonStyle(.plain)

                let pending = suggestions.filter { s in !methods.contains { $0.name.lowercased() == s.0.lowercased() } }
                if !pending.isEmpty {
                    Text("RÁPIDO").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                    FlowLayout(spacing: 8) {
                        ForEach(pending, id: \.0) { s in
                            Button { editing = PaymentMethod(name: s.0, kind: s.1) } label: {
                                Label(s.0, systemImage: s.1.icon)
                                    .font(.kuki(14)).foregroundStyle(K.ink)
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(K.card, in: .capsule)
                                    .overlay(Capsule().stroke(K.line, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(K.bg)
        .sheet(item: $editing) { m in
            PaymentMethodEditor(method: m, isNew: !methods.contains { $0.id == m.id }) { saved in
                if let i = methods.firstIndex(where: { $0.id == saved.id }) { methods[i] = saved } else { methods.append(saved) }
                Store.methods = methods
            } onDelete: { gone in
                methods.removeAll { $0.id == gone.id }
                Store.methods = methods
            }
            .presentationDetents([.medium, .large])
        }
    }
}

struct PaymentMethodEditor: View {
    @State var method: PaymentMethod
    @State private var isMain = false
    @State private var balance = 0
    @State private var loadedBalance: Int?
    // Tarjeta de crédito: se guardan en su deuda de Metas (la crea si no tiene)
    @State private var limit = 0
    @State private var rate = 0.0
    @State private var cutoff = 0
    @State private var payDay = 0
    @State private var fee = 0
    @Query private var movements: [Movement]
    let isNew: Bool
    let onSave: (PaymentMethod) -> Void
    let onDelete: (PaymentMethod) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @AppStorage("isPro", store: Store.defaults) private var isPro = false
    private var debts: [Goal] { goals.filter { $0.kind == .debt } }

    private var valid: Bool {
        !method.name.trimmingCharacters(in: .whitespaces).isEmpty && (method.last4.isEmpty || method.last4.count == 4)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: isNew ? "Nuevo medio de pago" : "Editar")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(PaymentMethod.Kind.choices, id: \.self) { k in
                        let on = method.kind == k
                        Button { withAnimation(.snappy) { method.kind = k; if !k.usesCard { method.last4 = "" } } } label: {
                            VStack(spacing: 6) {
                                Image(systemName: k.icon).font(.system(size: 18, weight: .bold)).foregroundStyle(K.inkDeep)
                                    .frame(width: 44, height: 44).background(Color(hex: k.hex), in: .rect(cornerRadius: 14))
                                Text(k.name).font(.kuki(12, .bold)).foregroundStyle(K.ink)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(on ? K.card : .clear, in: .rect(cornerRadius: 18))
                            .overlay(RoundedRectangle(cornerRadius: 18).stroke(on ? K.ink : K.line, lineWidth: on ? 2 : 1.5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                field("Nombre") {
                    TextField(method.kind == .credit ? "Ej. Visa Bancolombia" : method.kind == .wallet ? "Ej. Nequi" : "Ej. Débito Davivienda",
                              text: $method.name)
                        .font(.kuki(17, .semibold))
                }
                if method.kind.usesCard {
                    field("Últimos 4 dígitos (opcional)") {
                        HStack(spacing: 6) {
                            Text("••").font(.kuki(17, .bold)).foregroundStyle(K.muted)
                            TextField("0292", text: $method.last4)
                                .keyboardType(.numberPad)
                                .font(.kuki(17, .semibold))
                                .onChange(of: method.last4) { method.last4 = String(method.last4.filter(\.isNumber).prefix(4)) }
                        }
                    }
                    Text("Solo los últimos 4, como aparecen en el extracto (*0292). Nunca el número completo.")
                        .font(.kuki(12, .medium)).foregroundStyle(K.muted)
                }
                if method.kind == .credit { cardData } else { mainToggle }
                Button(isNew ? "Agregar" : "Guardar") {
                    method.name = method.name.trimmingCharacters(in: .whitespaces)
                    let d = Store.defaults
                    if isMain && method.kind != .credit {
                        d.set(method.id, forKey: PaymentMethod.mainKey)
                        if balance != loadedBalance ?? -1 {   // cambió el saldo (o es la primera vez): cuenta desde ahora
                            d.set(balance, forKey: "startBalance")
                            d.set(Date.now.timeIntervalSince1970, forKey: "startBalanceAt")
                        }
                    } else if d.string(forKey: PaymentMethod.mainKey) == method.id { d.removeObject(forKey: PaymentMethod.mainKey) }
                    if method.kind == .credit { saveCard() }
                    onSave(method)
                    dismiss()
                }
                .buttonStyle(PrimaryButton())
                .disabled(!valid).opacity(valid ? 1 : 0.4)
                if !isNew {
                    Button("Eliminar", role: .destructive) { onDelete(method); dismiss() }
                        .font(.kuki(16, .bold)).foregroundStyle(K.coral).frame(maxWidth: .infinity)
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(K.bg)
        .onAppear {
            isMain = Store.defaults.string(forKey: PaymentMethod.mainKey) == method.id
            if isMain { loadedBalance = Stats.cash(movements); balance = max(0, loadedBalance ?? 0) }
            if let g = linked { (limit, rate, cutoff, payDay, fee) = (g.creditLimit, g.interestRate, g.cutoffDay, g.paymentDay, g.cardFee) }
        }
    }

    private var linked: Goal? { debts.first { $0.uid == method.debtID } }

    private var mainToggle: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $isMain.animation(.snappy)) { Text("Cuenta principal").font(.kuki(16, .bold)).foregroundStyle(K.ink) }
                .tint(K.mint).padding(.horizontal, 14).padding(.vertical, 10).kukiCard(radius: 18)
            Text("Aquí vive tu saldo: los ingresos entran aquí y solo los gastos con este medio lo bajan. Solo puede haber una.")
                .font(.kuki(12, .medium)).foregroundStyle(K.muted)
            if isMain {
                field("¿Cuánto tienes hoy en esta cuenta?") {
                    MoneyField(value: $balance).keyboardType(.numberPad).font(.kuki(20, .heavy))
                }
                .padding(.top, 6)
            }
        }
    }

    /// Datos del extracto. Con ellos Kuki arma el ciclo (corte → pago), la cuota de cada mes y los consejos en la deuda.
    private var cardData: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("DATOS DE LA TARJETA").font(.kuki(12, .heavy)).foregroundStyle(K.muted).padding(.top, 4)
            Text("Están en tu extracto o en la app del banco. Con ellos Kuki te dice cuándo y cuánto pagar para no pagar intereses de más.")
                .font(.kuki(12, .medium)).foregroundStyle(K.muted)
            HStack(spacing: 10) {
                field("Día de corte") { dayPicker($cutoff) }
                field("Día de pago") { dayPicker($payDay) }
            }
            field("Tasa E.A. (%)") {
                TextField("Ej. 28,5", value: $rate.orEmpty, format: .number).keyboardType(.decimalPad).font(.kuki(17, .semibold))
            }
            field("Cupo total") { MoneyField(value: $limit).keyboardType(.numberPad).font(.kuki(17, .semibold)) }
            field("Cuota de manejo al mes") { MoneyField(value: $fee).keyboardType(.numberPad).font(.kuki(17, .semibold)) }
            Text("Kuki crea la deuda de esta tarjeta en Metas: cada compra la sube y pagar la tarjeta no se resta dos veces de «Te quedan». No gasta cupo del plan gratis.")
                .font(.kuki(12, .medium)).foregroundStyle(K.muted)
        }
    }

    private func dayPicker(_ day: Binding<Int>) -> some View {
        Menu {
            Picker("", selection: day) {
                Text("No sé").tag(0)
                ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
            }
        } label: {
            HStack {
                Text(day.wrappedValue == 0 ? "No sé" : "El \(day.wrappedValue)").font(.kuki(17, .semibold))
                    .foregroundStyle(day.wrappedValue == 0 ? K.muted : K.ink)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(K.muted)
            }
        }
    }

    /// Guarda los datos en la deuda de la tarjeta. Si no tenía, la crea y le pasa las compras viejas con esta tarjeta.
    private func saveCard() {
        let g: Goal
        if let linked { g = linked } else {
            g = Goal(kind: .debt, name: method.label.isEmpty ? "Tarjeta de crédito" : method.label, emoji: "💳", target: 0)
            g.icon = "creditcard.fill"
            g.hex = 0xFFB8A3
            context.insert(g)
            for m in movements where m.amount < 0 && m.paymentMethod == method.label && m.chargedDebtID.isEmpty && m.goalID.isEmpty {
                m.chargedDebtID = g.uid
            }
            method.debtID = g.uid
        }
        g.debtType = Goal.DebtType.card.rawValue // una deuda ligada a una tarjeta es de tarjeta, aunque la hayan creado antes con otro tipo
        (g.creditLimit, g.interestRate, g.cutoffDay, g.paymentDay, g.cardFee) = (limit, min(max(rate, 0), 100), cutoff, payDay, fee)
        try? context.save()
    }

    private func field<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.kuki(13, .heavy)).foregroundStyle(K.muted)
            content().padding(14).kukiCard(radius: 18)
        }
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
    @State private var limits = CategoryLimit.all
    @State private var editingLimit: LimitSheet.Edit?
    @State private var name = ""
    @State private var icon = CustomCategory.symbols[0]
    @State private var hex = CustomCategory.palette[5]
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "Categorías")

                Text("CREAR UNA").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                HStack(spacing: 10) {
                    TextField("Nombre, ej. Mascotas", text: $name)
                        .font(.kuki(17, .semibold))
                        .foregroundStyle(K.ink)
                        .focused($typing)
                        .submitLabel(.done)
                        .onSubmit(add)
                    IconButton(icon: $icon, hex: Binding(get: { Int(hex) }, set: { hex = UInt($0) }), symbols: CustomCategory.symbols)
                    Button(action: add) {
                        Image(systemName: "plus").font(.system(size: 16, weight: .bold)).foregroundStyle(K.onButton)
                            .frame(width: 42, height: 42).background(K.button, in: .circle)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
                    .accessibilityLabel("Crear categoría")
                }
                .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 10)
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
                                limitButton(c.id, c.name)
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
                            limitButton(c.rawValue, c.name)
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
                Text("Toca «Tope» para poner lo máximo que quieres gastar al mes en una categoría; Kuki te avisa al 80% y al 100%. Apaga las que no uses para que no aparezcan al anotar.")
                    .font(.kuki(12, .medium)).foregroundStyle(K.muted)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(K.bg)
        .onChange(of: customs) { CustomCategory.all = customs }
        .onChange(of: hidden) { CustomCategory.hidden = hidden }
        .onChange(of: limits) { CategoryLimit.all = limits; Store.didChange() }
        .sheet(item: $editingLimit) { e in
            LimitSheet(edit: e, limit: Binding(get: { limits[e.key] }, set: { limits[e.key] = $0 }))
                .presentationDetents([.medium])
        }
    }

    /// "Tope" o el monto puesto; abre el alert para cambiarlo.
    private func limitButton(_ key: String, _ name: String) -> some View {
        let limit = limits[key]
        return Button {
            editingLimit = .init(key: key, name: name, icon: Category(rawValue: key)?.icon ?? CustomCategory.find(key)?.symbol ?? "tag.fill",
                                 color: Category(rawValue: key)?.color ?? CustomCategory.find(key)?.color ?? K.mintSoft)
        } label: {
            Text(limit?.money ?? "Tope")
                .font(.kuki(13, .bold)).foregroundStyle(limit == nil ? K.muted : K.inkDeep)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(limit == nil ? K.bg : K.mintSoft, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(limit.map { "Tope de \(name): \($0.money)" } ?? "Poner tope a \(name)")
    }

    private func add() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, !customs.contains(where: { $0.name.lowercased() == clean.lowercased() }) else { return }
        withAnimation { customs.append(CustomCategory(name: String(clean.prefix(24)), icon: icon, hex: hex)) }
        name = ""
        typing = false
    }
}

// MARK: - Plan PRO

struct ProView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Auth.self) private var auth
    /// Mientras Apple procesa la compra (su hoja puede tardar en aparecer y en confirmar).
    @State private var buying = false
    @State private var done = false
    @State private var problem: String?

    var body: some View {
        // PRO es Kuki ✨ sin límite (va por nuestro servidor): sin cuenta, primero crearla
        if auth.isGuest { LoginView(allowGuest: false) }
        else if done { welcome }
        else {
            store
                .overlay { if buying { busy } }
                .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                    Button("OK", role: .cancel) {}
                }
        }
    }

    private var busy: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView().controlSize(.large).tint(K.ink)
                Text("Procesando tu compra…").font(.kuki(16)).foregroundStyle(K.ink)
            }
            .padding(28)
            .background(K.bg, in: .rect(cornerRadius: 24))
        }
    }

    private var welcome: some View {
        VStack(spacing: 14) {
            Spacer()
            Text("🐷🎉").font(.system(size: 72))
            Text("¡Ya eres Kuki PRO!").font(.kuki(30, .black)).foregroundStyle(K.ink)
            Text("Kuki ✨ sin límite, metas ilimitadas y todos los compañeros. Gracias por apoyar a Kuki.")
                .font(.kuki(16, .medium)).foregroundStyle(K.muted).multilineTextAlignment(.center)
            Spacer()
            Button("Listo") { dismiss() }.buttonStyle(PrimaryButton())
        }
        .padding(24)
        .background(K.bg)
    }

    private var store: some View {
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
        .subscriptionStorePolicyDestination(url: URL(string: "https://getkuki.app/terminos/")!, for: .termsOfService)
        .subscriptionStorePolicyDestination(url: URL(string: "https://getkuki.app/privacidad/")!, for: .privacyPolicy)
        .tint(K.button)
        .containerBackground(K.bg, for: .subscriptionStoreFullHeight)
        .onInAppPurchaseStart { _ in buying = true }
        .onInAppPurchaseCompletion { _, result in
            switch result {
            case .success(.success(.verified(let t))):
                let pro = await Pro.didPurchase(.verified(t))
                buying = false
                if pro { withAnimation { done = true } }
                else { problem = "Apple dice que ya tienes la suscripción, pero no pudimos activarla. Toca «Restaurar suscripción» o escríbenos a soporte@getkuki.app." }
            case .success(.success(.unverified)):
                buying = false
                problem = "Apple no pudo verificar la compra. Toca «Restaurar compras» o inténtalo más tarde."
            case .success(.pending):
                buying = false
                problem = "Tu compra quedó pendiente de aprobación. Cuando Apple la apruebe, PRO se activa solo."
            case .success(.userCancelled):
                buying = false
            case .success:
                buying = false
            case .failure(let error):
                buying = false
                problem = "No se pudo completar la compra: \(error.localizedDescription)"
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
        Guide(id: "applepay", icon: "wave.3.right.circle.fill", color: K.mintSoft, title: "Apple Pay automático", steps: [], opensShortcuts: true),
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

/// Apple Pay automático: primero qué hace (y con qué cuenta), luego los pasos en Atajos.
struct ApplePayGuide: View {
    /// Atajo compartido por iCloud: trae la automatización «Transacción» con la acción de Kuki ya conectada.
    static let shortcutURL = URL(string: "https://www.icloud.com/shortcuts/32d5dce421864955ba28bf01b653ca5c")!
    @Query(filter: #Predicate<Movement> { $0.source == "applepay" }, sort: \.date, order: .reverse) private var paid: [Movement]
    @State private var methods = Store.methods
    @State private var showSteps = false
    @State private var step = 0       // 0 agregar atajo · 1 activar automatización · 2 todo listo
    @State private var opened = false // ya tocó el botón del paso: mostrar «Listo» / «Reintentar»
    @State private var editMethods = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var cards: [PaymentMethod] { methods.filter(\.kind.usesCard) }

    var body: some View {
        ScrollViewReader { scroll in
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(K.ink)
                            .frame(width: 40, height: 40).background(K.card, in: .circle)
                            .overlay(Circle().stroke(K.line, lineWidth: 1.5))
                    }
                    .accessibilityLabel("Cerrar")
                }
                .id("top")
                HStack(spacing: 14) {
                    Mascot(size: 64).background(Circle().fill(K.mint))
                    HStack(spacing: 5) {
                        ForEach(0..<3) { i in Circle().fill(K.muted.opacity(0.3 + Double(i) * 0.3)).frame(width: 7, height: 7) }
                    }
                    Image(systemName: "wallet.bifold.fill").font(.system(size: 28, weight: .bold)).foregroundStyle(K.inkDeep)
                        .frame(width: 64, height: 64).background(K.yellow, in: .circle)
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)

                Text(showSteps ? "Configúralo en Atajos" : "Que tus pagos con Apple Pay se anoten solos")
                    .font(.kuki(26, .black)).foregroundStyle(K.ink).fixedSize(horizontal: false, vertical: true)

                if let last = paid.first {
                    Label("Funcionando · último pago \(last.date.formatted(.relative(presentation: .named)))", systemImage: "checkmark.circle.fill")
                        .font(.kuki(14, .bold)).foregroundStyle(K.inkDeep)
                        .padding(.horizontal, 12).padding(.vertical, 8).background(K.mintSoft, in: .capsule)
                }

                if showSteps { stepList } else { benefits }

                cardsBox
            }
            .padding(20)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if !showSteps {
                    Button("Configurar Apple Pay") { withAnimation { showSteps = true; scroll.scrollTo("top") } }
                        .buttonStyle(PrimaryButton())
                } else if step == 2 {
                    Button("Entendido") { dismiss() }.buttonStyle(PrimaryButton())
                } else if opened {
                    Button("Listo") { withAnimation(.snappy) { step += 1; opened = false } }
                        .buttonStyle(PrimaryButton())
                    Button("Reintentar") { openStep() }
                        .font(.kuki(15, .bold)).foregroundStyle(K.ink)
                } else {
                    Button(step == 0 ? "Agregar atajo" : "Ir a Atajos") { openStep() }
                        .buttonStyle(PrimaryButton())
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(K.bg)
        }
        }
        .background(K.bg)
        .presentationDetents([.large])
        .sheet(isPresented: $editMethods, onDismiss: { methods = Store.methods }) { PaymentMethodsView() }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 18) {
            benefit("creditcard.fill", "Se anota solo.", "Cada vez que pagas con Apple Pay en una tienda, Kuki anota el monto y el comercio sin que abras la app.")
            benefit("arrow.triangle.branch", "Cae en la cuenta correcta.", "Kuki reconoce con qué tarjeta pagaste y lo anota en ese medio de pago. Si es de crédito, lo suma a su deuda y te pregunta a cuántas cuotas.")
            benefit("sparkles", "Aprende de ti.", "Sugiere la categoría por el comercio y recuerda tus cambios: corriges una compra una vez y las siguientes entran bien.")
            benefit("lock.shield.fill", "Tu tarjeta no se toca.", "Kuki solo recibe el monto, el comercio y el nombre de la tarjeta. No ve el número ni puede pagar con ella.")
        }
    }

    private func benefit(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(K.inkDeep)
                .frame(width: 40, height: 40).background(K.mintSoft, in: .circle)
            (Text(title).font(.kuki(16, .black)).foregroundColor(K.ink) + Text(" " + text).font(.kuki(16, .medium)).foregroundColor(K.muted))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Paso 1 abre el atajo compartido; paso 2, Atajos para encender la automatización.
    private func openStep() {
        openURL(step == 0 ? Self.shortcutURL : URL(string: "shortcuts://")!)
        opened = true
    }

    @ViewBuilder private var stepList: some View {
        if step == 2 {
            VStack(spacing: 10) {
                Text("¡Todo listo! 🎉").font(.kuki(28, .black)).foregroundStyle(K.ink)
                Text("Tu próximo pago con Apple Pay se anota solo en Kuki.")
                    .font(.kuki(16, .medium)).foregroundStyle(K.muted).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 12)
        } else {
            VStack(alignment: .leading, spacing: 18) {
                stepRow(0, "Agrega el atajo", "Toca «Agregar atajo» y luego «Agregar» en Atajos.")
                // iOS 27 trae la automatización dentro del atajo compartido; antes hay que crearla a mano
                if #available(iOS 27, *) {
                    stepRow(1, "Activa la automatización", "Viene apagada. En Atajos ve a «Automatización» y enciende «Kuki - Apple Pay».")
                } else {
                    stepRow(1, "Crea la automatización", "En Atajos ve a «Automatización» → «Nueva automatización» → «Billetera». Elige tus tarjetas, marca «Ejecutar inmediatamente» y escoge el atajo «Kuki - Apple Pay».")
                }
            }
        }
    }

    private func stepRow(_ i: Int, _ title: String, _ detail: String) -> some View {
        let done = step > i
        return HStack(alignment: .top, spacing: 12) {
            Group {
                if done { Image(systemName: "checkmark").font(.system(size: 13, weight: .black)) }
                else { Text("\(i + 1)").font(.kuki(15, .black)) }
            }
            .foregroundStyle(K.inkDeep)
            .frame(width: 30, height: 30).background(done ? K.mint : K.yellow, in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.kuki(17, .heavy)).strikethrough(done)
                Text(detail).font(.kuki(14, .medium)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(done ? K.muted : K.ink)
            Spacer(minLength: 4)
            if done {
                Button("Reintentar") { withAnimation(.snappy) { step = i; opened = false } }
                    .font(.kuki(13, .bold)).foregroundStyle(K.ink)
                    .padding(.horizontal, 12).padding(.vertical, 7).background(K.card, in: .capsule)
                    .overlay(Capsule().stroke(K.line, lineWidth: 1.5))
            }
        }
        .opacity(step < i ? 0.45 : 1) // el siguiente se ve, pero apagado
    }

    /// Las tarjetas de Kuki que Apple Pay puede reconocer: por los últimos 4 o por el mismo nombre que en Wallet.
    private var cardsBox: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tus tarjetas en Kuki").font(.kuki(17, .black)).foregroundStyle(K.ink)
            if cards.isEmpty {
                Text("Agrega tus tarjetas para que cada pago caiga en su cuenta. Sin ellas, igual se anota, pero sin medio de pago.")
                    .font(.kuki(14, .medium)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(cards) { m in
                HStack(spacing: 12) {
                    Image(systemName: m.kind.icon).font(.system(size: 14, weight: .bold)).foregroundStyle(K.inkDeep)
                        .frame(width: 34, height: 34).background(m.color, in: .rect(cornerRadius: 11))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.label).font(.kuki(15)).foregroundStyle(K.ink).lineLimit(1)
                        Text(m.last4.isEmpty ? "Usa el mismo nombre que en Wallet" : m.kind.name + (m.debtID.isEmpty ? "" : " · suma a su deuda"))
                            .font(.kuki(13, .medium)).foregroundStyle(K.muted).lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: m.last4.isEmpty ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(m.last4.isEmpty ? K.coral : K.mint)
                }
            }
            Button(cards.isEmpty ? "Agregar tarjetas" : "Editar medios de pago") { editMethods = true }
                .font(.kuki(15, .bold)).foregroundStyle(K.ink)
        }
        .padding(16)
        .background(K.card, in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(K.line, lineWidth: 1.5))
    }
}

// MARK: - Confirmación al estilo Kuki

/// Hoja corta para confirmar algo (cerrar sesión, eliminar…) con los colores y botones de Kuki.
struct KukiConfirm: View {
    let icon: String
    let title: String
    let message: String
    let confirm: String
    var destructive = true
    let action: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 24, weight: .bold)).foregroundStyle(K.inkDeep)
                .frame(width: 60, height: 60)
                .background(destructive ? K.coral.opacity(0.45) : K.mintSoft, in: .rect(cornerRadius: 19))
                .padding(.top, 6)
            Text(title).font(.kuki(22, .black)).foregroundStyle(K.ink).multilineTextAlignment(.center)
            Text(message).font(.kuki(15, .medium)).foregroundStyle(K.muted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: action)
            } label: {
                Text(confirm).font(.kuki(18)).foregroundStyle(destructive ? .white : K.onButton)
                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                    .background(destructive ? K.coral : K.button, in: .capsule)
            }
            .buttonStyle(.plain)
            Button("Cancelar") { dismiss() }
                .font(.kuki(16, .bold)).foregroundStyle(K.ink)
                .padding(.vertical, 4)
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .background(K.bg)
        .presentationDragIndicator(.visible)
    }
}

extension View {
    func kukiConfirm(isPresented: Binding<Bool>, icon: String, title: String, message: String, confirm: String,
                     destructive: Bool = true, height: CGFloat = 360, action: @escaping () -> Void) -> some View {
        sheet(isPresented: isPresented) {
            KukiConfirm(icon: icon, title: title, message: message, confirm: confirm, destructive: destructive, action: action)
                .presentationDetents([.height(height)])
        }
    }
}

/// "Exportar datos": la copia (.json, la misma que va a la nube y que Importar lee) o los movimientos (.csv / .xlsx, PRO) y abre compartir.
enum DataExport {
    enum Format: String { case json, csv, xlsx }

    /// Copia completa (.json, siempre todo) o movimientos del periodo (.csv / .xlsx).
    @MainActor static func share(_ format: Format, since: Date?, until: Date?, done: @escaping () -> Void = {}) {
        let ctx = ModelContext(Store.container)
        let day = Date.now.formatted(Self.day)
        let file = FileManager.default.temporaryDirectory.appending(path: format == .json ? "Kuki copia \(day).json" : "Kuki movimientos \(day).\(format.rawValue)")
        switch format {
        case .json: try? CloudBackup.encoder.encode(CloudBackup.snapshot(ctx)).write(to: file)
        case .csv: try? Data(csv(ctx, since: since, until: until).utf8).write(to: file)
        case .xlsx: try? xlsx(ctx, since: since, until: until).write(to: file)
        }
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
        var top = root
        while let next = top.presentedViewController { top = next }
        let vc = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        vc.completionWithItemsHandler = { _, _, _, _ in done() }
        top.present(vc, animated: true)
    }

    /// RootView ya usa .fileImporter (extractos) y SwiftUI solo presenta uno por jerarquía, así que acá va el selector de UIKit.
    @MainActor static func pick(_ done: @escaping (URL) -> Void) {
        picker.done = done
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: [.json])
        vc.delegate = picker
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
        var top = root
        while let next = top.presentedViewController { top = next }
        top.present(vc, animated: true)
    }
    private static let picker = Picker()
    private final class Picker: NSObject, UIDocumentPickerDelegate {
        var done: ((URL) -> Void)?
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { urls.first.map { done?($0) } }
    }

    /// Suma lo que no esté (por uid); nunca borra ni cambia nada. Devuelve el mensaje para mostrar.
    @MainActor static func importBackup(_ url: URL, into context: ModelContext) -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let snap = try? CloudBackup.decoder.decode(CloudBackup.Snapshot.self, from: data) else {
            return "Ese archivo no es una copia de Kuki."
        }
        let added = CloudBackup.merge(snap, into: context)
        Store.didChange()
        return added == 0 ? "Ya tenías todo lo de esa copia." : "Listo, " + (added == 1 ? "se agregó 1 dato" : "se agregaron \(added) datos") + ". No se borró ni cambió nada de lo que tenías."
    }

    /// Fecha local (por defecto .iso8601 va en UTC: de noche en Colombia ya sería mañana).
    static let day = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()

    static let header = ["Fecha", "Descripción", "Categoría", "Monto", "Medio de pago", "Origen"]

    /// Movimientos del periodo, del más nuevo al más viejo.
    static func movements(_ ctx: ModelContext, since: Date?, until: Date?) -> [Movement] {
        let from = since ?? .distantPast, to = until ?? .distantFuture
        return (try? ctx.fetch(FetchDescriptor<Movement>(predicate: #Predicate { $0.date >= from && $0.date < to }, sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
    }

    /// Con ";" porque Excel en español usa la coma para decimales; el BOM hace que Excel lea bien las tildes.
    static func csv(_ ctx: ModelContext, since: Date? = nil, until: Date? = nil) -> String {
        func cell(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        let rows = movements(ctx, since: since, until: until).map { m in
            [m.date.formatted(day), cell(m.title), cell(m.categoryName), String(m.amount), cell(m.paymentMethod), cell(m.sourceLabel ?? "")].joined(separator: ";")
        }
        return "\u{FEFF}" + ([header.joined(separator: ";")] + rows).joined(separator: "\n")
    }

    /// Excel de verdad: el monto va como número (se puede sumar) y el texto como texto.
    /// ponytail: .xlsx mínimo (una hoja, sin estilos, zip sin comprimir). Agregar formato de moneda si lo piden.
    static func xlsx(_ ctx: ModelContext, since: Date? = nil, until: Date? = nil) -> Data {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        func text(_ ref: String, _ s: String) -> String { "<c r=\"\(ref)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(esc(s))</t></is></c>" }
        let cols = ["A", "B", "C", "D", "E", "F"]
        var rows = ["<row r=\"1\">" + zip(cols, header).map { text("\($0)1", $1) }.joined() + "</row>"]
        for (i, m) in movements(ctx, since: since, until: until).enumerated() {
            let r = i + 2
            rows.append("<row r=\"\(r)\">" + text("A\(r)", m.date.formatted(day)) + text("B\(r)", m.title) + text("C\(r)", m.categoryName)
                        + "<c r=\"D\(r)\"><v>\(m.amount)</v></c>" + text("E\(r)", m.paymentMethod) + text("F\(r)", m.sourceLabel ?? "") + "</row>")
        }
        let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
        let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let files: [(String, String)] = [
            ("[Content_Types].xml", xml + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/></Types>"),
            ("_rels/.rels", xml + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"\(rel)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>"),
            ("xl/workbook.xml", xml + "<workbook xmlns=\"\(main)\" xmlns:r=\"\(rel)\"><sheets><sheet name=\"Movimientos\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>"),
            ("xl/_rels/workbook.xml.rels", xml + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"\(rel)/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>"),
            ("xl/worksheets/sheet1.xml", xml + "<worksheet xmlns=\"\(main)\"><sheetViews><sheetView workbookViewId=\"0\"><pane ySplit=\"1\" topLeftCell=\"A2\" state=\"frozen\"/></sheetView></sheetViews><cols><col min=\"1\" max=\"1\" width=\"12\" customWidth=\"1\"/><col min=\"2\" max=\"2\" width=\"34\" customWidth=\"1\"/><col min=\"3\" max=\"3\" width=\"18\" customWidth=\"1\"/><col min=\"4\" max=\"4\" width=\"14\" customWidth=\"1\"/><col min=\"5\" max=\"6\" width=\"18\" customWidth=\"1\"/></cols><sheetData>" + rows.joined() + "</sheetData></worksheet>"),
        ]
        return Zip.stored(files.map { ($0.0, Data($0.1.utf8)) })
    }
}

/// Zip sin compresión (método "stored"): suficiente para un .xlsx y sin dependencias.
enum Zip {
    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1 }
        }
        return ~crc
    }

    static func stored(_ files: [(name: String, data: Data)]) -> Data {
        func le16(_ v: Int) -> Data { withUnsafeBytes(of: UInt16(v).littleEndian) { Data($0) } }
        func le32(_ v: UInt32) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
        var out = Data(), central = Data()
        for f in files {
            let name = Data(f.name.utf8), crc = crc32(f.data), size = UInt32(f.data.count), offset = UInt32(out.count)
            // versión 2.0, sin flags, método 0 (stored), fecha 1980-01-01
            let common = le16(0) + le16(0) + le16(0) + le16(0x21) + le32(crc) + le32(size) + le32(size) + le16(name.count) + le16(0)
            out += le32(0x0403_4B50) + le16(20) + common + name + f.data
            central += le32(0x0201_4B50) + le16(20) + le16(20) + common + le16(0) + le16(0) + le16(0) + le32(0) + le32(offset) + name
        }
        let start = UInt32(out.count)
        return out + central + le32(0x0605_4B50) + le16(0) + le16(0) + le16(files.count) + le16(files.count)
            + le32(UInt32(central.count)) + le32(start) + le16(0)
    }
}

// MARK: - Exportar

/// Elige qué exportar: la copia completa (gratis) o los movimientos de un periodo en Excel o .csv (PRO).
struct ExportSheet: View {
    enum Period: String, CaseIterable, Identifiable {
        case month = "Este mes", lastMonth = "Mes pasado", quarter = "Últimos 3 meses", year = "Este año", all = "Todo"
        var id: Self { self }
        /// (desde, hasta); nil = sin límite.
        var range: (Date?, Date?) {
            let cal = Calendar.current
            let month = cal.dateInterval(of: .month, for: .now)!.start
            switch self {
            case .month: return (month, nil)
            case .lastMonth: return (cal.date(byAdding: .month, value: -1, to: month), month)
            case .quarter: return (cal.date(byAdding: .month, value: -2, to: month), nil)
            case .year: return (cal.dateInterval(of: .year, for: .now)?.start, nil)
            case .all: return (nil, nil)
            }
        }
    }

    @State private var format = DataExport.Format.json
    private var sheet: Bool { format != .json }
    @State private var period = Period.month
    @State private var showPro = false
    @AppStorage("isPro", store: Store.defaults) private var isPro = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(title: "Exportar datos")
            option(.json, icon: "doc.zipper", title: "Copia de Kuki (.json)", detail: "Todo: movimientos, metas, deudas y gastos fijos. Para importarla en otro iPhone.")
            option(.xlsx, icon: "tablecells", title: "Movimientos en Excel (.xlsx)", detail: "Con los montos como números, listos para sumar.", pro: !isPro)
            option(.csv, icon: "doc.plaintext", title: "Movimientos (.csv)", detail: "Para Numbers, Google Sheets u otra app.", pro: !isPro)
            if sheet {
                Text("Periodo").font(.kuki(15)).foregroundStyle(K.ink)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Period.allCases) { p in
                            Button(p.rawValue) { period = p }
                                .font(.kuki(14, .bold))
                                .foregroundStyle(period == p ? K.onButton : K.ink)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(period == p ? K.button : K.card, in: .capsule)
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            Button(sheet && !isPro ? "Ver Kuki PRO" : "Exportar") {
                if sheet && !isPro { showPro = true; return }
                let (from, to) = period.range
                // Compartir se abre encima de esta hoja; al terminar (o cancelar) se cierra la hoja
                DataExport.share(format, since: from, until: to) { dismiss() }
            }
            .buttonStyle(PrimaryButton())
        }
        .padding(20)
        .background(K.bg)
        .presentationDetents([.height(sheet ? 570 : 480)])
        .animation(.snappy, value: format)
        .sheet(isPresented: $showPro) { ProView() }
    }

    private func option(_ value: DataExport.Format, icon: String, title: String, detail: String, pro: Bool = false) -> some View {
        Button { format = value } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 17, weight: .bold)).foregroundStyle(K.inkDeep)
                    .frame(width: 38, height: 38).background(K.mintSoft, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title).font(.kuki(16)).foregroundStyle(K.ink)
                        if pro {
                            Text("PRO").font(.kuki(11, .black)).foregroundStyle(K.inkDeep)
                                .padding(.horizontal, 7).padding(.vertical, 2).background(K.yellow, in: .capsule)
                        }
                    }
                    Text(detail).font(.kuki(13, .medium)).foregroundStyle(K.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: format == value ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22)).foregroundStyle(format == value ? K.income : K.muted)
            }
            .padding(14)
            .kukiCard(radius: 18)
        }
        .buttonStyle(.plain)
    }
}
