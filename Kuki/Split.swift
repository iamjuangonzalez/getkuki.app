import SwiftUI
import SwiftData

/// Gastos divididos: pagaste todo y otros te deben su parte. Solo en este iPhone, sin cuentas de los demás.
enum Split {
    static let choices = [2, 3, 4, 5, 6]

    /// Lo que te deben si pagaste `total` entre `people`: todo menos tu parte (tu parte se redondea hacia abajo).
    static func owed(_ total: Int, people: Int) -> Int { people > 1 ? total - total / people : 0 }

    /// Entre cuántos se dividió un gasto (1 = no se dividió).
    static func people(_ m: Movement) -> Int {
        let total = -m.amount, mine = total - m.owed
        return m.owed > 0 && mine > 0 ? Int((Double(total) / Double(mine)).rounded()) : 1
    }

    /// Lo que le toca a cada persona, para el mensaje de cobro.
    static func share(_ m: Movement) -> Int { min(-m.amount / max(people(m), 1), m.owedLeft) }

    /// Te pagaron: la plata vuelve a tu cuenta, pero no cuenta como ingreso.
    @MainActor static func paid(_ m: Movement, _ amount: Int, context: ModelContext) {
        let x = min(amount, m.owedLeft)
        guard x > 0 else { return }
        // ponytail: borrar el «Te pagaron» después no devuelve la deuda; enlazarlos si alguien lo pide
        let back = Movement(title: "Te pagaron · \(m.title)", category: .income, amount: x,
                            paymentMethod: PaymentMethod.main?.label ?? "")
        back.isTransfer = true
        m.owedPaid += x
        context.insert(back)
        try? context.save()
        Store.didChange(recordedToday: false)
        UndoToast.shared.show("Anoté +\(x.money) de \(m.title)") {
            m.owedPaid -= x
            context.delete(back)
            try? context.save()
            Store.didChange()
        }
    }
}

/// Fila «Dividir»: No, entre 2, entre 3… Muestra cuánto te deben.
struct SplitRow: View {
    @Binding var people: Int
    let total: Int

    var body: some View {
        Menu {
            Picker("Dividir", selection: $people) {
                Text("No dividir").tag(1)
                ForEach(Split.choices, id: \.self) { Text("Entre \($0) personas").tag($0) }
            }
        } label: {
            HStack(spacing: 12) {
                Text("Dividir").font(.kuki(15, .semibold)).foregroundStyle(K.muted)
                Spacer(minLength: 8)
                Text(people == 1 ? "No" : "Entre \(people) · te deben \(Split.owed(total, people: people).money)")
                    .font(.kuki(16, .bold)).foregroundStyle(people == 1 ? K.muted : K.ink)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(K.muted)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Tarjeta de Inicio: aparece solo si alguien te debe algo.
struct OwedCard: View {
    @Query(filter: #Predicate<Movement> { $0.owed > 0 }) private var split: [Movement]
    @State private var open = false

    var body: some View {
        let pending = split.filter { $0.owedLeft > 0 }
        if !pending.isEmpty {
            Button { open = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "person.2.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(K.inkDeep)
                        .frame(width: 38, height: 38).background(K.mintSoft, in: .rect(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Te deben \(pending.reduce(0) { $0 + $1.owedLeft }.money)").font(.kuki(15, .heavy)).foregroundStyle(K.ink)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Text(pending.count == 1 ? "1 gasto dividido" : "\(pending.count) gastos divididos")
                            .font(.kuki(13, .semibold)).foregroundStyle(K.muted).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(K.muted)
                }
                .padding(12)
                .kukiCard(radius: 20)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) { OwedSheet().presentationDetents([.medium, .large]) }
        }
    }
}

/// Lista de lo que te deben: cobrar por WhatsApp (o lo que elijas) y marcar lo que ya te pagaron.
struct OwedSheet: View {
    @Query(filter: #Predicate<Movement> { $0.owed > 0 }, sort: \Movement.date, order: .reverse) private var split: [Movement]
    @Environment(\.modelContext) private var context
    @State private var paying: Movement?
    @State private var paidText = ""

    var body: some View {
        let pending = split.filter { $0.owedLeft > 0 }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SheetHeader(title: "Te deben")
                if pending.isEmpty {
                    Text("Nadie te debe nada 🎉").font(.kuki(16, .bold)).foregroundStyle(K.muted)
                        .frame(maxWidth: .infinity).padding(24)
                }
                ForEach(pending) { m in row(m) }
            }
            .padding(20)
        }
        .background(K.bg)
        .alert("¿Cuánto te pagaron?", isPresented: Binding(get: { paying != nil }, set: { if !$0 { paying = nil } })) {
            TextField("Monto", text: $paidText).keyboardType(.numberPad)
            Button("Anotar") {
                if let m = paying { Split.paid(m, Int(paidText.filter(\.isNumber)) ?? 0, context: context) }
                paying = nil
            }
            Button("Cancelar", role: .cancel) { paying = nil }
        } message: {
            Text("Vuelve a tu cuenta, pero no cuenta como ingreso.")
        }
    }

    private func row(_ m: Movement) -> some View {
        let es = Locale(identifier: "es_CO")
        let day = m.date.formatted(.dateTime.day().month(.wide).locale(es))
        let short = m.date.formatted(.dateTime.day().month(.abbreviated).locale(es))
        let message = "Hola 👋 Me debes \(Split.share(m).money) de \(m.title) (\(day)). ¡Gracias!"
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                FixedGlyph(icon: m.displayIcon, size: 16)
                    .frame(width: 38, height: 38).background(m.displayColor, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 1) {
                    Text(m.title).font(.kuki(15, .heavy)).foregroundStyle(K.ink).lineLimit(1)
                    Text("\(short) · pagaste \((-m.amount).money)").font(.kuki(13, .semibold)).foregroundStyle(K.muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(m.owedLeft.money).font(.kuki(16, .heavy)).foregroundStyle(K.ink).lineLimit(1).fixedSize()
            }
            HStack(spacing: 10) {
                ShareLink(item: message) {
                    Label("Cobrar", systemImage: "paperplane.fill")
                        .font(.kuki(14, .bold)).foregroundStyle(K.ink)
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(K.line, in: .capsule)
                }
                Button {
                    paidText = String(Split.share(m))
                    paying = m
                } label: {
                    Label("Me pagó", systemImage: "checkmark")
                        .font(.kuki(14, .bold)).foregroundStyle(K.onButton)
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(K.button, in: .capsule)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .kukiCard(radius: 20)
    }
}
