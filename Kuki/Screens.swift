import SwiftUI
import SwiftData

struct MovementsView: View {
    @Query(sort: \Movement.date, order: .reverse) private var movements: [Movement]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Movimientos").font(.kuki(32, .black)).foregroundStyle(K.ink).padding(.top, 8)
                if movements.isEmpty {
                    EmptyMovements()
                } else {
                    MovementList(items: movements)
                    Text("Mantén presionado un movimiento para eliminarlo")
                        .font(.kuki(13, .medium))
                        .foregroundStyle(K.muted)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(K.bg)
    }
}

struct MoreView: View {
    @AppStorage("budget", store: Store.defaults) private var budget = 2_000_000

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Más").font(.kuki(32, .black)).foregroundStyle(K.ink).padding(.top, 8)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Presupuesto mensual").font(.kuki(17)).foregroundStyle(K.ink)
                    HStack(spacing: 4) {
                        Text("$").font(.kuki(28, .black))
                        TextField("Monto", value: $budget, format: .number.locale(Locale(identifier: "es_CO")))
                            .keyboardType(.numberPad)
                            .font(.kuki(28, .black))
                    }
                    .foregroundStyle(K.ink)
                    Text("Kuki usa este monto para calcular cuánto te queda en el mes.")
                        .font(.kuki(13, .medium))
                        .foregroundStyle(K.muted)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .kukiCard()
            }
            .padding(.horizontal, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(K.bg)
    }
}
