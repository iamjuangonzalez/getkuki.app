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
                    Text("Desliza un movimiento a la izquierda para eliminarlo")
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
