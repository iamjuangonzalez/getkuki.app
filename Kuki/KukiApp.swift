import SwiftUI

@main
struct KukiApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
            .modelContainer(for: Movement.self)
    }
}

struct RootView: View {
    @State private var tab = 0
    @Namespace private var ns
    private let tabs = [("Inicio", "house.fill"), ("Movimientos", "list.bullet"),
                        ("Metas", "target"), ("Más", "ellipsis")]

    var body: some View {
        ZStack(alignment: .bottom) {
            switch tab {
            case 0: HomeView(tab: $tab)
            case 1: MovementsView()
            case 3: MoreView()
            default:
                Text("Pronto 🐷")
                    .font(.kuki(22))
                    .foregroundStyle(K.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(K.bg)
            }

            HStack(spacing: 4) {
                ForEach(tabs.indices, id: \.self) { i in
                    Button {
                        withAnimation(.spring(duration: 0.3)) { tab = i }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tabs[i].1).font(.system(size: 19, weight: .bold))
                                .frame(height: 24)
                            Text(tabs[i].0).font(.kuki(11))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .contentShape(.capsule)
                        .foregroundStyle(tab == i ? .white : K.ink)
                        .background {
                            if tab == i {
                                Capsule().fill(K.ink).matchedGeometryEffect(id: "tab", in: ns)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            .kukiCard(radius: 34)
            .padding(.horizontal, 20)
        }
        .sensoryFeedback(.selection, trigger: tab)
    }
}
