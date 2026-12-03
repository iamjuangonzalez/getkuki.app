import SwiftUI
import SwiftData

extension Diagnosis.Level? {
    var color: Color {
        switch self {
        case .green: K.mint
        case .yellow: K.yellow
        case .red: K.coral
        case nil: K.line
        }
    }
    var label: String {
        switch self {
        case .green: "Bien"
        case .yellow: "Atención"
        case .red: "Riesgo"
        case nil: "Sin datos"
        }
    }
}

/// Resultado del diagnóstico en una línea, para el Home y "Tu mes".
struct DiagnosisRow: View {
    let result: Diagnosis.Result

    var body: some View {
        HStack(spacing: 12) {
            ScoreRing(score: result.score, size: 46, line: 5)
            VStack(alignment: .leading, spacing: 1) {
                Text("Tu salud financiera").font(.kuki(16, .heavy)).foregroundStyle(K.ink)
                Text(subtitle).font(.kuki(13, .medium)).foregroundStyle(K.muted).lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(K.muted)
        }
        .padding(14)
        .kukiCard(radius: 22)
        .contentShape(.rect)
    }

    private var subtitle: String {
        guard result.score != nil else { return "Anota tus ingresos y deudas para verla" }
        let alerts = result.flags.count
        return alerts == 0 ? "\(result.scoreLabel) · sin alertas" : "\(result.scoreLabel) · \(alerts) \(alerts == 1 ? "alerta" : "alertas")"
    }
}

/// Anillo del puntaje Kuki 0–100.
struct ScoreRing: View {
    let score: Int?
    var size: CGFloat = 120
    var line: CGFloat = 12

    private var level: Diagnosis.Level? {
        guard let score else { return nil }
        return score >= 60 ? .green : score >= 40 ? .yellow : .red
    }

    var body: some View {
        ZStack {
            Circle().stroke(K.line, lineWidth: line)
            Circle()
                .trim(from: 0, to: CGFloat(score ?? 0) / 100)
                .stroke(level.color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(score.map(String.init) ?? "–")
                .font(.kuki(size * 0.34, .black))
                .foregroundStyle(K.ink)
                .contentTransition(.numericText())
        }
        .frame(width: size, height: size)
        .animation(.snappy, value: score)
        .accessibilityElement()
        .accessibilityLabel(score.map { "Puntaje Kuki \($0) de 100" } ?? "Sin puntaje todavía")
    }
}

struct DiagnosisView: View {
    @Query private var movements: [Movement]
    @Query private var goals: [Goal]
    @Query private var fixed: [FixedExpense]
    @State private var showPlan = false

    var body: some View {
        let r = Diagnosis.evaluate(movements: movements, goals: goals, fixed: fixed)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "Tu diagnóstico")
                hero(r)
                if !r.flags.isEmpty { flags(r.flags) }
                Text("CÓMO VAS").font(.kuki(12, .heavy)).foregroundStyle(K.muted)
                ForEach(r.indicators) { indicator($0) }
                if goals.contains(where: { $0.kind == .debt }) {
                    Button { showPlan = true } label: {
                        Label("Ver mi plan de pago", systemImage: "chart.line.downtrend.xyaxis")
                    }
                    .buttonStyle(PrimaryButton())
                }
                Text("El puntaje Kuki es una guía propia con tus datos en la app. No es tu puntaje en Datacrédito ni TransUnion, y no es asesoría financiera.")
                    .font(.kuki(12, .medium)).foregroundStyle(K.muted)
            }
            .padding(20)
        }
        .background(K.bg)
        .sheet(isPresented: $showPlan) { DebtPlanView() }
    }

    private func hero(_ r: Diagnosis.Result) -> some View {
        HStack(spacing: 18) {
            ScoreRing(score: r.score, size: 104, line: 11)
            VStack(alignment: .leading, spacing: 4) {
                Text("Puntaje Kuki").font(.kuki(13, .heavy)).foregroundStyle(K.muted)
                Text(r.scoreLabel).font(.kuki(28, .black)).foregroundStyle(K.ink)
                Text(r.monthlyIncome > 0 ? "Calculado con \(r.monthlyIncome.money) que te entran al mes" : "Anota tus ingresos para un diagnóstico completo")
                    .font(.kuki(13, .medium)).foregroundStyle(K.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .kukiCard()
    }

    private func flags(_ flags: [Diagnosis.Flag]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(flags.count == 1 ? "1 alerta" : "\(flags.count) alertas", systemImage: "exclamationmark.triangle.fill")
                .font(.kuki(15, .heavy)).foregroundStyle(K.inkDeep)
            ForEach(flags) { f in
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.title).font(.kuki(15, .heavy)).foregroundStyle(K.inkDeep)
                    Text(f.detail).font(.kuki(13, .medium)).foregroundStyle(K.inkDeep.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(K.coral.opacity(0.3), in: .rect(cornerRadius: 22))
    }

    private func indicator(_ i: Diagnosis.Indicator) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(i.title).font(.kuki(16, .heavy)).foregroundStyle(K.ink)
                Spacer(minLength: 8)
                Text(i.level.label).font(.kuki(12, .heavy)).foregroundStyle(K.inkDeep)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(i.level.color.opacity(i.level == nil ? 1 : 0.85), in: .capsule)
            }
            Text(i.value).font(.kuki(24, .black)).foregroundStyle(K.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(i.meaning).font(.kuki(14, .semibold)).foregroundStyle(K.ink).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "arrow.turn.down.right").font(.system(size: 12, weight: .bold))
                Text(i.action).fixedSize(horizontal: false, vertical: true)
            }
            .font(.kuki(13, .medium)).foregroundStyle(K.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .kukiCard(radius: 22)
        .accessibilityElement(children: .combine)
    }
}
