import SwiftUI
import SwiftData

@main
struct KukiApp: App {
    var body: some Scene {
        WindowGroup { AppGate() }
            .modelContainer(container)
    }

    private var container: ModelContainer {
        #if DEBUG
        if Demo.on { Demo.prepare(); return Demo.container }
        #endif
        return Store.container
    }
}

/// Primera vez → onboarding; sin sesión → login; con sesión → la app.
struct AppGate: View {
    @State private var auth = Auth()
    @AppStorage("onboarded", store: Store.defaults) private var onboarded = false
    @AppStorage("appearance", store: Store.defaults) private var appearance = "system"

    var body: some View {
        Group {
            if !onboarded {
                OnboardingView { onboarded = true }
            } else if !auth.signedIn {
                LoginView()
            } else {
                RootView()
            }
        }
        .transition(.opacity)
        .animation(.snappy, value: onboarded)
        .animation(.snappy, value: auth.signedIn)
        .environment(auth)
        .task {
            #if DEBUG
            if Demo.on { auth.devSignIn(); return }
            #endif
            await Pro.refresh()
        }
        .task { await Pro.listen() }
        .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
    }
}

struct RootView: View {
    @State private var tab = 0
    @State private var showAdd = false
    #if DEBUG
    init() {
        if Demo.on { _tab = State(initialValue: Demo.tab); _showAdd = State(initialValue: Demo.openAdd) }
    }
    #endif
    @Namespace private var ns
    @Environment(\.scenePhase) private var phase
    @State private var keyboardUp = false
    private let tabs = [("Inicio", "house.fill"), ("Movimientos", "list.bullet"),
                        ("Kuki", "sparkles"), ("Más", "ellipsis")]

    var body: some View {
        ZStack(alignment: .bottom) {
            switch tab {
            case 0: HomeView(tab: $tab, showAdd: $showAdd)
            case 1: MovementsView()
            case 3: SettingsView()
            default: ChatView()
            }

            VStack(spacing: 10) {
                UndoToastView()
                if !keyboardUp { tabBar }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            // Con teclado físico iOS igual "muestra" una barrita: solo cuenta si ocupa espacio de verdad
            let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .zero
            keyboardUp = frame.height > 150 && frame.minY < UIScreen.main.bounds.height
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        .overlay(alignment: .top) {
            // Franja detrás del reloj y la batería para que el contenido no se superponga al hacer scroll
            K.bg.ignoresSafeArea(edges: .top).frame(height: 0).allowsHitTesting(false)
        }
        .sensoryFeedback(.selection, trigger: tab)
        .task {
            await Reminder.requestPermission()
            Reminder.scheduleWeekly()
        }
        .onChange(of: phase, initial: true) { _, now in
            if now == .active, Store.defaults.bool(forKey: "openAdd") {
                // Pedido desde Siri, el Centro de Control, el botón de Acción o el widget
                Store.defaults.set(false, forKey: "openAdd")
                tab = 0
                showAdd = true
            }
            if now == .active { Task { await Pro.refresh() } }
            if now == .background { Store.didChange() }
        }
    }

    private var tabBar: some View {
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
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
