import SwiftUI
import SwiftData

// MARK: - Plantillas

struct FixedTemplate: Identifiable {
    let name: String
    let kind: FixedExpense.Kind
    let icon: String
    let hex: Int
    var cancelURL = ""
    var id: String { name }

    // Logos de Simple Icons (CC0) en Assets "brand-…", solo dentro de la app (nunca en el ícono ni en capturas).
    // "brandc-…" son logos a color (se muestran tal cual sobre fondo claro u oscuro). Disney+ aún usa ícono de Apple.
    static let all: [FixedTemplate] = [
        .init(name: "Netflix", kind: .subscription, icon: "brand-netflix", hex: 0xE50914, cancelURL: "https://www.netflix.com/cancelplan"),
        .init(name: "Spotify", kind: .subscription, icon: "brand-spotify", hex: 0x1ED760, cancelURL: "https://www.spotify.com/account/subscription/"),
        .init(name: "ChatGPT", kind: .subscription, icon: "brand-openai", hex: 0x111111, cancelURL: "https://chatgpt.com/#settings/Account"),
        .init(name: "Claude Pro", kind: .subscription, icon: "brand-claude", hex: 0xD97757, cancelURL: "https://claude.ai/settings/billing"),
        .init(name: "YouTube Premium", kind: .subscription, icon: "brand-youtube", hex: 0xFF0000, cancelURL: "https://www.youtube.com/paid_memberships"),
        .init(name: "Disney+", kind: .subscription, icon: "sparkles", hex: 0x9CC3FF, cancelURL: "https://www.disneyplus.com/account"),
        .init(name: "Prime Video", kind: .subscription, icon: "brand-primevideo", hex: 0x0779FF, cancelURL: "https://www.primevideo.com/settings"),
        .init(name: "iCloud+", kind: .subscription, icon: "brand-icloud", hex: 0x3693F3, cancelURL: Self.apple),
        .init(name: "Apple Music", kind: .subscription, icon: "brand-applemusic", hex: 0xFA243C, cancelURL: Self.apple),
        .init(name: "Arriendo", kind: .home, icon: "house.fill", hex: 0xC9B6FF),
        .init(name: "Administración", kind: .home, icon: "building.2.fill", hex: 0xE8DFD2),
        .init(name: "Luz", kind: .home, icon: "bolt.fill", hex: 0xFFD43B),
        .init(name: "Agua", kind: .home, icon: "drop.fill", hex: 0x9CC3FF),
        .init(name: "Gas", kind: .home, icon: "flame.fill", hex: 0xFFB8A3),
        .init(name: "Internet", kind: .home, icon: "wifi", hex: 0xB5EAD7),
        .init(name: "Celular", kind: .home, icon: "iphone", hex: 0xFFC2DD),
        .init(name: "Gimnasio", kind: .home, icon: "dumbbell.fill", hex: 0x8BE5B6),
        .init(name: "Prepagada", kind: .home, icon: "cross.case.fill", hex: 0xB5EAD7),
    ]
    /// Más suscripciones para el buscador de "Más suscripciones" (logos de Simple Icons).
    static let more: [FixedTemplate] = [
        ("Max", "hbomax", 0x111111), ("Paramount+", "paramountplus", 0x0064FF), ("Crunchyroll", "crunchyroll", 0xFF5E00),
        ("Apple TV+", "appletv", 0x111111), ("DAZN", "dazn", 0x111111), ("MUBI", "mubi", 0x111111),
        ("YouTube Music", "youtubemusic", 0xFF0000), ("Deezer", "deezer", 0xA238FF), ("TIDAL", "tidal", 0x111111),
        ("SoundCloud", "soundcloud", 0xFF5500), ("Gemini", "c-gemini", 0xF4F1EC), ("Grok", "grok", 0x111111), ("Together AI", "c-together", 0xF4F1EC), ("Perplexity", "perplexity", 0x1FB8CD),
        ("Cursor", "cursor", 0x111111), ("GitHub Copilot", "githubcopilot", 0x111111), ("Notion", "notion", 0x111111),
        ("Figma", "figma", 0xF24E1E), ("Grammarly", "grammarly", 0x027E6F), ("Zoom", "zoom", 0x0B5CFF),
        ("Google Drive", "googledrive", 0x4285F4), ("Google Fotos", "googlephotos", 0x4285F4), ("Dropbox", "dropbox", 0x0061FF),
        ("Duolingo", "duolingo", 0x58CC02), ("Platzi", "platzi", 0x98CA3F), ("Coursera", "coursera", 0x0056D2),
        ("Udemy", "udemy", 0xA435F0), ("Audible", "audible", 0xF8991C), ("PSN Plus", "c-psn", 0x111111),
        ("Apple Arcade", "applearcade", 0x111111), ("Twitch", "twitch", 0x9146FF), ("Discord Nitro", "discord", 0x5865F2),
        ("Patreon", "patreon", 0x111111), ("Tinder", "tinder", 0xFF6B6B), ("Strava", "strava", 0xFC4C02), ("Uber One", "uber", 0x111111),
    ].map { name, slug, hex in
        FixedTemplate(name: name, kind: .subscription, icon: slug.hasPrefix("c-") ? "brandc-\(slug.dropFirst(2))" : "brand-\(slug)", hex: hex,
                      cancelURL: ["appletv", "applearcade"].contains(slug) ? apple : "")
    }
    /// Todas las suscripciones conocidas, para el buscador.
    static var subscriptions: [FixedTemplate] {
        (all.filter { $0.kind == .subscription } + more).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Suscripciones pagadas con Apple: se cancelan desde los ajustes del iPhone.
    static let apple = "itms-apps://apps.apple.com/account/subscriptions"
}

// MARK: - Lista

struct FixedExpensesView: View {
    @Query(sort: \FixedExpense.createdAt) private var items: [FixedExpense]
    @State private var editing: FixedDraft?
    @State private var showBrands = false
    @State private var picked: FixedDraft?   // se abre al cerrar el buscador (no se pueden apilar dos hojas a la vez)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "Gastos fijos")
                if !items.isEmpty { summary }
                ForEach(FixedExpense.Kind.allCases, id: \.self) { kind in
                    let group = items.filter { $0.kind == kind }.sorted { $0.nextDue() < $1.nextDue() }
                    if !group.isEmpty {
                        Text(kind.title.uppercased()).font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                        VStack(spacing: 0) {
                            ForEach(group) { f in
                                if f != group.first { RowDivider() }
                                Button { editing = FixedDraft(f) } label: { row(f) }.buttonStyle(.plain)
                            }
                        }
                        .kukiCard()
                    }
                }
                templates
            }
            .padding(20)
        }
        .background(K.bg)
        .sheet(item: $editing) { FixedEditor(draft: $0) }
        .sheet(isPresented: $showBrands, onDismiss: { editing = picked; picked = nil }) {
            BrandPicker(added: Set(items.map { $0.name.lowercased() })) { picked = $0; showBrands = false }
        }
    }

    private var summary: some View {
        let month = items.reduce(0) { $0 + $1.perMonth }
        let subs = items.filter { $0.kind == .subscription }.reduce(0) { $0 + $1.perMonth }
        return VStack(alignment: .leading, spacing: 6) {
            Text("Al mes pagas").font(.kuki(14, .bold)).foregroundStyle(K.muted)
            Text(month.money).font(.kuki(34, .black)).foregroundStyle(K.ink).tracking(-1)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text("\((month * 12).money) al año" + (subs > 0 ? " · \(subs.money) en suscripciones" : ""))
                .font(.kuki(14, .semibold)).foregroundStyle(K.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .kukiCard()
    }

    private func row(_ f: FixedExpense) -> some View {
        HStack(spacing: 14) {
            FixedGlyph(icon: f.icon, size: 15)
                .frame(width: 34, height: 34).background(f.color, in: .rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 2) {
                Text(f.name).font(.kuki(16)).foregroundStyle(K.ink).lineLimit(1)
                Text([f.dueText, f.paymentMethod.isEmpty ? nil : f.paymentMethod].compactMap { $0 }.joined(separator: " · "))
                    .font(.kuki(13, .medium)).foregroundStyle(K.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(f.amount.money).font(.kuki(16, .heavy)).foregroundStyle(K.ink)
                if f.cycle == .yearly { Text("al año").font(.kuki(12, .medium)).foregroundStyle(K.muted) }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
        .contentShape(.rect)
    }

    private func templateChip(_ t: FixedTemplate) -> some View {
        chip {
            HStack(spacing: 7) {
                FixedGlyph(icon: t.icon, size: 11)
                    .frame(width: 24, height: 24).background(Color(hex: UInt(t.hex)), in: .rect(cornerRadius: 7))
                Text(t.name)
            }
        } action: { editing = FixedDraft(t) }
    }

    private var templates: some View {
        let added = Set(items.map { $0.name.lowercased() })
        var left = FixedTemplate.all.filter { !added.contains($0.name.lowercased()) }
        #if DEBUG
        if Demo.on { left.removeAll { $0.icon.hasPrefix("brand") } } // capturas de la App Store sin logos de marcas
        #endif
        return VStack(alignment: .leading, spacing: 10) {
            Text(items.isEmpty ? "¿QUÉ PAGAS CADA MES?" : "AGREGAR").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
            if items.isEmpty {
                Text("Agrega tus suscripciones y servicios. Kuki te avisa antes de cada cobro y te dice cuánto se te va al año.")
                    .font(.kuki(14, .medium)).foregroundStyle(K.muted)
            }
            FlowLayout(spacing: 8) {
                ForEach(left.filter { $0.kind == .subscription }) { templateChip($0) }
                chip { Label("Más suscripciones", systemImage: "magnifyingglass") } action: { showBrands = true }
                ForEach(left.filter { $0.kind == .home }) { templateChip($0) }
                chip { Label("Otro gasto", systemImage: "plus") } action: { editing = FixedDraft() }
            }
        }
    }
}

private func chip<L: View>(@ViewBuilder _ label: () -> L, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        label()
            .font(.kuki(14, .bold))
            .foregroundStyle(K.ink)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(K.card, in: .capsule)
            .overlay(Capsule().stroke(K.line, lineWidth: 1.5))
    }
    .buttonStyle(.plain)
}

// MARK: - Buscador de suscripciones

struct BrandPicker: View {
    let added: Set<String>
    let onPick: (FixedDraft) -> Void
    @State private var query = ""

    private var results: [FixedTemplate] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return FixedTemplate.subscriptions.filter { !added.contains($0.name.lowercased()) && (q.isEmpty || $0.name.localizedCaseInsensitiveContains(q)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeader(title: "Suscripciones")
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .bold)).foregroundStyle(K.muted)
                TextField("Buscar, ej. Max, Duolingo…", text: $query)
                    .font(.kuki(16, .semibold)).foregroundStyle(K.ink)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(K.muted) }
                        .accessibilityLabel("Borrar búsqueda")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .kukiCard(radius: 20)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 10)], spacing: 16) {
                    ForEach(results) { t in
                        Button { onPick(FixedDraft(t)) } label: {
                            VStack(spacing: 6) {
                                FixedGlyph(icon: t.icon, size: 24)
                                    .frame(width: 58, height: 58)
                                    .background(Color(hex: UInt(t.hex)), in: .rect(cornerRadius: 17))
                                Text(t.name).font(.kuki(12, .bold)).foregroundStyle(K.ink)
                                    .multilineTextAlignment(.center).lineLimit(2)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 4)

                VStack(spacing: 8) {
                    if results.isEmpty { Text("No está en la lista").font(.kuki(15, .bold)).foregroundStyle(K.muted) }
                    Button {
                        var d = FixedDraft()
                        d.kind = .subscription
                        d.name = query.trimmingCharacters(in: .whitespaces)
                        onPick(d)
                    } label: {
                        Label(query.isEmpty ? "Crear otra suscripción" : "Crear \"\(query.trimmingCharacters(in: .whitespaces))\"", systemImage: "plus")
                            .font(.kuki(16, .bold)).foregroundStyle(K.ink)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .kukiCard(radius: 20)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 20)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .padding([.horizontal, .top], 20)
        .background(K.bg)
    }
}

/// Ícono de un gasto fijo: logo de marca en blanco ("brand-…"), logo a color ("brandc-…") o símbolo de Apple.
struct FixedGlyph: View {
    let icon: String
    let size: CGFloat
    /// false cuando va sobre fondo claro (la grilla del editor sin seleccionar)
    var onColor = true

    var body: some View {
        if icon.hasPrefix("brandc-") {
            Image(icon).resizable().renderingMode(.original).scaledToFit()
                .frame(width: size * 1.3, height: size * 1.3)
        } else if icon.hasPrefix("brand-") {
            Image(icon).resizable().renderingMode(.template).scaledToFit()
                .frame(width: size * 1.15, height: size * 1.15)
                .foregroundStyle(onColor ? .white : K.ink)
        } else {
            Image(systemName: icon).font(.system(size: size, weight: .bold))
                .foregroundStyle(onColor ? K.inkDeep : K.ink)
        }
    }
}

extension FixedExpense.Kind {
    var title: String { self == .subscription ? "Suscripciones" : "Hogar y servicios" }
}

extension FixedExpense {
    /// "Hoy", "Mañana", "En 3 días" o "Día 15".
    var dueText: String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: nextDue()).day ?? 0
        switch days {
        case 0: return "Se cobra hoy"
        case 1: return "Se cobra mañana"
        case 2...7: return "En \(days) días"
        default: return nextDue().formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_CO")))
        }
    }
}

// MARK: - Editor

struct FixedDraft: Identifiable {
    let id = UUID()
    var item: FixedExpense?
    var kind: FixedExpense.Kind = .home
    var name = ""
    var amount = 0
    var cycle: FixedExpense.Cycle = .monthly
    var day = Calendar.current.component(.day, from: .now)
    var month = Calendar.current.component(.month, from: .now)
    var icon = "repeat"
    var hex = 0xE8DFD2
    var paymentMethod = ""
    var cancelURL = ""

    init() {}
    init(_ t: FixedTemplate) { kind = t.kind; name = t.name; icon = t.icon; hex = t.hex; cancelURL = t.cancelURL }
    init(_ f: FixedExpense) {
        item = f; kind = f.kind; name = f.name; amount = f.amount; cycle = f.cycle; day = f.day; month = f.month
        icon = f.icon; hex = f.hex; paymentMethod = f.paymentMethod; cancelURL = f.cancelURL
    }
}

struct FixedEditor: View {
    @State var draft: FixedDraft
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var wentToCancel = false
    private let methods = Store.paymentMethods
    private let months: [String] = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "es_CO")
        return cal.monthSymbols.map(\.capitalized)
    }()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: draft.item == nil ? "Nuevo gasto fijo" : "Editar")

                Picker("Tipo", selection: $draft.kind) {
                    ForEach(FixedExpense.Kind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                HStack(spacing: 12) {
                    FixedGlyph(icon: draft.icon, size: 20)
                        .frame(width: 52, height: 52).background(Color(hex: UInt(draft.hex)), in: .rect(cornerRadius: 16))
                    TextField(draft.kind == .subscription ? "Ej. Netflix" : "Ej. Arriendo", text: $draft.name)
                        .font(.kuki(18, .semibold))
                        .padding(14).kukiCard(radius: 18)
                }

                if draft.kind == .subscription, let item = draft.item, let url = cancelLink { cancelCard(item, url) }

                field("Cuánto se cobra") {
                    HStack(spacing: 4) {
                        Text(Currency.current.symbol).font(.kuki(17, .bold))
                        TextField("0", value: $draft.amount, format: .number.locale(Currency.current.locale))
                            .keyboardType(.numberPad)
                            .font(.kuki(17, .semibold))
                    }
                }

                field("Cada cuánto") {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Ciclo", selection: $draft.cycle) {
                            Text("Cada mes").tag(FixedExpense.Cycle.monthly)
                            Text("Cada año").tag(FixedExpense.Cycle.yearly)
                        }
                        .pickerStyle(.segmented)
                        HStack {
                            Text("Se cobra el").font(.kuki(16, .semibold))
                            Spacer()
                            Picker("Día", selection: $draft.day) { ForEach(1...31, id: \.self) { Text("día \($0)").tag($0) } }
                            if draft.cycle == .yearly {
                                Picker("Mes", selection: $draft.month) {
                                    ForEach(1...12, id: \.self) { Text(months[$0 - 1]).tag($0) }
                                }
                            }
                        }
                        .tint(K.ink)
                    }
                }

                if !methods.isEmpty {
                    field("Con qué pagas (opcional)") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(methods, id: \.self) { m in
                                    let on = draft.paymentMethod == m
                                    Button { draft.paymentMethod = on ? "" : m } label: {
                                        Text(m).font(.kuki(14, .bold))
                                            .foregroundStyle(on ? K.onButton : K.ink)
                                            .padding(.horizontal, 12).padding(.vertical, 7)
                                            .background(on ? K.button : K.line, in: .capsule)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                field("Ícono y color") {
                    VStack(spacing: 12) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 8) {
                            ForEach(symbols, id: \.self) { s in
                                Button { draft.icon = s } label: {
                                    FixedGlyph(icon: s, size: 16, onColor: draft.icon == s)
                                        .frame(width: 34, height: 34)
                                        .background(draft.icon == s ? Color(hex: UInt(draft.hex)) : .clear, in: .rect(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        HStack {
                            ForEach(CustomCategory.palette, id: \.self) { h in
                                Button { draft.hex = Int(h) } label: {
                                    Circle().fill(Color(hex: h)).frame(width: 28, height: 28)
                                        .overlay(Circle().stroke(K.ink, lineWidth: draft.hex == Int(h) ? 2.5 : 0).padding(-4))
                                }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity)
                                .accessibilityLabel("Color")
                                .accessibilityAddTraits(draft.hex == Int(h) ? .isSelected : [])
                            }
                        }
                    }
                }

                if draft.kind == .subscription {
                    field("Link para cancelar (opcional)") {
                        TextField("https://…", text: $draft.cancelURL)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .font(.kuki(15, .semibold))
                    }
                }

                Button(draft.item == nil ? "Agregar" : "Guardar") { save() }
                    .buttonStyle(PrimaryButton())
                    .disabled(!valid)
                    .opacity(valid ? 1 : 0.4)
                    .padding(.top, 6)

                if let item = draft.item {
                    Button("Eliminar", role: .destructive) {
                        context.delete(item)
                        try? context.save()
                        dismiss()
                    }
                    .font(.kuki(16, .bold))
                    .foregroundStyle(K.coral)
                    .frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(K.ink)
            .padding(20)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(K.bg)
    }

    private var cancelLink: URL? {
        let raw = draft.cancelURL.trimmingCharacters(in: .whitespaces)
        guard !raw.isEmpty else { return nil }
        return URL(string: raw.contains("://") ? raw : "https://" + raw)
    }

    /// Kuki no cancela por ti: abre la página oficial y, al volver, ofrece quitarla de la lista.
    private func cancelCard(_ item: FixedExpense, _ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Si la cancelas, ahorras \((item.perMonth * 12).money) al año")
                .font(.kuki(17, .heavy)).foregroundStyle(K.ink)
            Text(url.scheme == "itms-apps" ? "Se paga con Apple: se cancela desde las suscripciones de tu iPhone."
                                           : "Te llevamos a la página oficial de \(item.name) para cancelarla.")
                .font(.kuki(13, .medium)).foregroundStyle(K.muted)
            Button {
                openURL(url)
                withAnimation { wentToCancel = true }
            } label: {
                Label("Ir a cancelar", systemImage: "arrow.up.right")
                    .font(.kuki(16, .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(K.coral, in: .capsule)
            }
            .buttonStyle(.plain)
            if wentToCancel {
                Button {
                    context.delete(item)
                    try? context.save()
                    dismiss()
                } label: {
                    Text("Ya la cancelé, quitarla").font(.kuki(15, .bold)).foregroundStyle(K.ink)
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(K.line, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .kukiCard()
    }

    /// Los íconos de categorías más el de la plantilla si no está en la lista.
    private var symbols: [String] {
        CustomCategory.symbols.contains(draft.icon) ? CustomCategory.symbols : [draft.icon] + CustomCategory.symbols.dropLast()
    }

    private var valid: Bool { !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && draft.amount > 0 }

    private func field<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.kuki(13, .heavy)).foregroundStyle(K.muted)
            content().padding(14).kukiCard(radius: 18)
        }
    }

    private func save() {
        let name = String(draft.name.trimmingCharacters(in: .whitespaces).prefix(40))
        let f = draft.item ?? FixedExpense(kind: draft.kind, name: name, amount: draft.amount, day: draft.day, icon: draft.icon, hex: draft.hex)
        f.kind = draft.kind
        f.name = name
        f.amount = draft.amount
        f.cycle = draft.cycle
        f.day = draft.day
        f.month = draft.month
        f.icon = draft.icon
        f.hex = draft.hex
        f.paymentMethod = draft.paymentMethod
        f.cancelURL = draft.kind == .subscription ? draft.cancelURL.trimmingCharacters(in: .whitespaces) : ""
        if draft.item == nil { context.insert(f) }
        try? context.save()
        dismiss()
    }
}

// MARK: - Ícono de marca en los movimientos

extension FixedTemplate {
    /// Clave para reconocer la marca en un movimiento: "NETFLIX.COM" → netflix, "Claude Pro" → claude.
    /// Solo marcas con logo y claves de 4+ letras, para no confundir (ej. "Max").
    // ponytail: búsqueda lineal en ~45 plantillas por fila; un diccionario si llegan a cientos
    fileprivate static let brandKeys: [(key: String, template: FixedTemplate)] = (all + more)
        .filter { $0.icon.hasPrefix("brand") }
        .compactMap { t in
            var key = t.name.lowercased()
            for suffix in [" plus", "+", " premium", " pro"] where key.hasSuffix(suffix) { key = String(key.dropLast(suffix.count)) }
            key = key.filter(\.isLetter)
            return key.count >= 4 ? (key, t) : nil
        }

    static func brand(for title: String) -> FixedTemplate? {
        let letters = title.lowercased().filter(\.isLetter)
        return brandKeys.first { letters.contains($0.key) }?.template
    }
}

extension Movement {
    /// Ícono que se muestra: el propio, el de la marca si es una suscripción conocida, o el de la categoría.
    var displayIcon: String {
        if !iconOverride.isEmpty { return iconOverride }
        if amount < 0, let t = FixedTemplate.brand(for: title) { return t.icon }
        return categoryIcon
    }
    var displayColor: Color {
        if hexOverride != 0 { return Color(hex: UInt(hexOverride)) }
        if iconOverride.isEmpty, amount < 0, let t = FixedTemplate.brand(for: title) { return Color(hex: UInt(t.hex)) }
        return categoryColor
    }
}
