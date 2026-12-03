import SwiftUI
import PhotosUI
import VisionKit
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
    @State private var adding: AddPrefill?
    @State private var showVoice = false
    @State private var showScanner = false
    @State private var showPhotos = false
    @State private var photo: PhotosPickerItem?
    @State private var queued: AddPrefill?   // se abre al cerrar la hoja anterior (no se apilan dos hojas)
    @State private var focusChat = false
    @State private var reading = false
    #if DEBUG
    init() {
        if Demo.on { _tab = State(initialValue: Demo.tab); _adding = State(initialValue: Demo.openAdd ? AddPrefill() : nil) }
    }
    #endif
    @Namespace private var ns
    @Environment(\.scenePhase) private var phase
    @State private var keyboardUp = false
    private let tabs = [("Inicio", "house.fill"), ("Kuki", "sparkles"),
                        ("Metas", "target"), ("Más", "ellipsis")]

    var body: some View {
        ZStack(alignment: .bottom) {
            switch tab {
            case 1: ChatView(startTyping: $focusChat)
            case 2: GoalsView()
            case 3: SettingsView()
            default: HomeView()
            }

            VStack(spacing: 10) {
                UndoToastView()
                if reading {
                    Label("Leyendo el recibo…", systemImage: "doc.text.viewfinder")
                        .font(.kuki(14, .bold)).foregroundStyle(K.ink)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .kukiCard(radius: 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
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
        .sheet(item: $adding) { AddExpenseView(prefill: $0) }
        .sheet(isPresented: $showVoice, onDismiss: openQueued) {
            VoiceCaptureView { queued = $0; showVoice = false }
        }
        .fullScreenCover(isPresented: $showScanner) {
            ReceiptScanner { image in
                showScanner = false
                if let image { read(image) }
            }
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $showPhotos, selection: $photo, matching: .images)
        .onChange(of: photo) {
            guard let item = photo else { return }
            photo = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { read(image) }
            }
        }
        .task {
            await Reminder.requestPermission()
            Reminder.scheduleWeekly()
        }
        .onChange(of: phase, initial: true) { _, now in
            if now == .active, Store.defaults.bool(forKey: "openAdd") {
                // Pedido desde Siri, el Centro de Control, el botón de Acción o el widget
                Store.defaults.set(false, forKey: "openAdd")
                adding = AddPrefill()
            }
            if now == .active { Task { await Pro.refresh() } }
            if now == .background { Store.didChange() }
        }
    }

    private func openQueued() { adding = queued; queued = nil }

    /// Lee el recibo en el iPhone y abre "Nuevo gasto" con el total y el negocio.
    private func read(_ image: UIImage) {
        withAnimation { reading = true }
        Task {
            let prefill = await QuickParse.readReceipt(image)
            try? await Task.sleep(for: .milliseconds(350)) // deja terminar de cerrar la cámara
            withAnimation { reading = false }
            adding = prefill
        }
    }

    private var tabBar: some View {
        HStack(spacing: 10) {
            tabs4
            addButton
        }
        .padding(.horizontal, 20)
        .background(alignment: .bottom) {
            // Tapa el contenido que pasa por detrás, también en el espacio entre la barra y el +
            LinearGradient(colors: [K.bg.opacity(0), K.bg, K.bg], startPoint: .top, endPoint: .bottom)
                .frame(height: 130)
                .offset(y: 40)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// Tocar: nuevo gasto a mano. Mantener presionado: dictar, escribirle a Kuki o leer un recibo.
    private var addButton: some View {
        Menu {
            Button { showScanner = VNDocumentCameraViewController.isSupported; showPhotos = !showScanner } label: {
                Label("Foto del recibo", systemImage: "doc.text.viewfinder")
            }
            Button { showVoice = true } label: { Label("Dictar por voz", systemImage: "mic.fill") }
            Button { tab = 1; focusChat = true } label: { Label("Escribirle a Kuki", systemImage: "sparkles") }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(K.inkDeep)
                .frame(width: 66, height: 66)
                .background(K.mint, in: .circle)
                .overlay(Circle().stroke(K.buttonShadow.opacity(0.25), lineWidth: 1.5))
                .shadow(color: K.mint.opacity(0.45), radius: 10, y: 4)
        } primaryAction: {
            adding = AddPrefill()
        }
        .accessibilityLabel("Agregar gasto")
        .accessibilityHint("Mantén presionado para dictar, escribirle a Kuki o leer un recibo")
    }

    private var tabs4: some View {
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
    }
}
