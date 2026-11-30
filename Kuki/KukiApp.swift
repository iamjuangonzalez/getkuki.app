import SwiftUI
import SwiftData

@main
struct KukiApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
            .modelContainer(Store.container)
    }
}

struct RootView: View {
    @State private var tab = 0
    @State private var showAdd = false
    @Namespace private var ns
    @Environment(\.scenePhase) private var phase
    @AppStorage("appearance", store: Store.defaults) private var appearance = "system"
    private let tabs = [("Inicio", "house.fill"), ("Movimientos", "list.bullet"),
                        ("Kuki", "sparkles"), ("Más", "ellipsis")]

    var body: some View {
        ZStack(alignment: .bottom) {
            switch tab {
            case 0: HomeView(tab: $tab, showAdd: $showAdd)
            case 1: MovementsView()
            case 3: SettingsView()
            default:
                VStack(spacing: 8) {
                    Text("🐷✨").font(.system(size: 48))
                    Text("Tu asistente Kuki llega pronto").font(.kuki(20)).foregroundStyle(K.ink)
                }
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
                        .foregroundStyle(tab == i ? K.onButton : K.ink)
                        .background {
                            if tab == i {
                                Capsule().fill(K.button).matchedGeometryEffect(id: "tab", in: ns)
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
        .overlay(alignment: .top) {
            // Franja detrás del reloj y la batería para que el contenido no se superponga al hacer scroll
            K.bg.ignoresSafeArea(edges: .top).frame(height: 0).allowsHitTesting(false)
        }
        .sensoryFeedback(.selection, trigger: tab)
        .task {
            await Reminder.requestPermission()
            Reminder.scheduleWeekly()
        }
        .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
        .onChange(of: phase, initial: true) { _, now in
            if now == .active, Store.defaults.bool(forKey: "openAdd") {
                // Pedido desde Siri, el Centro de Control, el botón de Acción o el widget
                Store.defaults.set(false, forKey: "openAdd")
                tab = 0
                showAdd = true
            }
            if now == .background { Store.didChange() }
        }
    }
}
