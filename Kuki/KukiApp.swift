import SwiftUI
import PDFKit
import PhotosUI
import VisionKit
import SwiftData
import UserNotifications
import LocalAuthentication

@main
struct KukiApp: App {
    @UIApplicationDelegateAdaptor private var push: PushToken
    init() {
        #if DEBUG
        if Demo.on { return }       // los datos de demo no suben a iCloud
        #endif
        CloudPrefs.start()
        UNUserNotificationCenter.current().delegate = ForegroundBanners.shared
    }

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

/// Token de notificaciones push: se manda al servidor en el ping para poder escribirle desde el administrador.
final class PushToken: NSObject, UIApplicationDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        app.registerForRemoteNotifications()
        return true
    }
    func application(_ app: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        guard hex != Store.defaults.string(forKey: "pushToken") else { return }
        Store.defaults.set(hex, forKey: "pushToken")
        Store.defaults.set(0, forKey: "lastPing")   // token nuevo: avisar ya, sin esperar las 6 h
        Task { await Auth.ping() }
    }
}

/// Sin delegado, iOS esconde los avisos que llegan con Kuki abierta (p. ej. la alerta del 80% al anotar).
final class ForegroundBanners: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ForegroundBanners()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// Primera vez → onboarding; sin sesión → login; con sesión → la app.
struct AppGate: View {
    @State private var auth = Auth()
    @AppStorage("onboarded", store: Store.defaults) private var onboarded = false
    @AppStorage("appearance", store: Store.defaults) private var appearance = "system"
    @State private var restoring = false
    @AppStorage("faceIDLock", store: Store.defaults) private var faceIDLock = false
    @State private var locked = Store.defaults.bool(forKey: "faceIDLock")
    @State private var fromBackground = true     // pedir Face ID solo al volver, no tras cancelar el aviso
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if !onboarded {
                OnboardingView { onboarded = true }
            } else if !auth.signedIn {
                LoginView()
            } else if restoring {
                RestoreView(name: auth.user?.firstName) { restoring = false }
            } else {
                RootView()
            }
        }
        .transition(.opacity)
        .animation(.snappy, value: onboarded)
        .animation(.snappy, value: auth.signedIn)
        .animation(.snappy, value: restoring)
        .environment(auth)
        .task {
            #if DEBUG
            if Demo.on { auth.continueAsGuest(); return }
            #endif
            await Pro.refresh()
        }
        .task { await Pro.listen() }
        // Recién entró con cuenta (también si venía sin cuenta): RestoreView trae su copia y sube lo de este iPhone
        .onChange(of: auth.user?.id) { _, id in
            guard let id, !auth.isGuest, !id.isEmpty else { return }
            restoring = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .kukiSuspended)) { _ in auth.signOut() }
        .overlay { if locked && faceIDLock { LockView(unlock: unlock) } }
        .onChange(of: phase, initial: true) { _, now in
            guard faceIDLock else { return }
            if now == .background { locked = true; fromBackground = true }
            if now == .active, locked, fromBackground { fromBackground = false; unlock() }
        }
        .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
    }

    private func unlock() {
        Task {
            // Si Face ID falla, iOS ofrece el código del iPhone
            if (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Desbloquea Kuki")) == true {
                locked = false
            }
        }
    }
}

/// Tapa la app hasta que pase Face ID. También oculta los montos en el selector de apps.
struct LockView: View {
    let unlock: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            Text(Pet.current.emoji).font(.system(size: 72))
            Text("Kuki está bloqueada").font(.kuki(22, .black)).foregroundStyle(K.ink)
            Button(action: unlock) {
                Label("Desbloquear", systemImage: "faceid")
                    .font(.kuki(16)).foregroundStyle(K.onButton)
                    .padding(.horizontal, 28).padding(.vertical, 14)
                    .background(K.button, in: .capsule)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(K.bg)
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
    @State private var quickOpen = false
    @State private var showStatementPicker = false
    @State private var lockedPDF: PDFDocument?
    @State private var pdfPassword = ""
    @State private var statement: StatementJob?
    @State private var pendingStatement: String?
    @State private var askAIConsent = false
    @State private var statementError: String?
    @AppStorage("aiConsent", store: Store.defaults) private var aiConsent = false
    @Environment(Auth.self) private var auth
    @Environment(\.modelContext) private var context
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

            if quickOpen {
                // Oscurece la pantalla detrás de las opciones; tocar afuera las cierra
                Color.black.opacity(0.28).ignoresSafeArea()
                    .onTapGesture { closeQuick() }
                    .transition(.opacity)
            }

            VStack(spacing: 10) {
                if quickOpen { quickOptions }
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
            K.bg.overlay(Color.black.opacity(quickOpen ? 0.28 : 0))
                .ignoresSafeArea(edges: .top).frame(height: 0).allowsHitTesting(false)
        }
        .sensoryFeedback(.selection, trigger: tab)
        .onChange(of: tab) { if quickOpen { closeQuick() } }
        .sheet(item: $adding) { AddExpenseView(prefill: $0) }
        .tourOverlay([.plus, .done])
        .onChange(of: adding != nil) { if adding != nil, Tour.shared.step == .plus { Tour.shared.step = .amount } }
        .task {
            #if DEBUG
            if Demo.on { return }
            if UserDefaults.standard.bool(forKey: "tour") { Store.defaults.set(false, forKey: Tour.doneKey); try? await Task.sleep(for: .seconds(0.8)); Tour.shared.step = .plus; return } // -tour 1
            #endif
            try? await Task.sleep(for: .seconds(0.8)) // que Inicio termine de aparecer
            let expenses = (try? context.fetchCount(FetchDescriptor<Movement>(predicate: #Predicate { $0.amount < 0 }))) ?? 0
            Tour.shared.startIfNew(hasExpenses: expenses > 0)
        }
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
        .fileImporter(isPresented: $showStatementPicker, allowedContentTypes: [.pdf]) { result in
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let doc = PDFDocument(url: url) else { statementError = StatementError.unreadable.errorDescription; return }
            if doc.isLocked { pdfPassword = ""; lockedPDF = doc } else { prepare(doc) }
        }
        .alert("Este PDF tiene clave", isPresented: Binding(get: { lockedPDF != nil }, set: { if !$0 { lockedPDF = nil } })) {
            SecureField("Clave del PDF", text: $pdfPassword)
            Button("Abrir") {
                if let doc = lockedPDF, doc.unlock(withPassword: pdfPassword) { lockedPDF = nil; prepare(doc) }
                else { lockedPDF = nil; statementError = "La clave no es correcta. Suele ser tu número de cédula." }
            }
            Button("Cancelar", role: .cancel) { lockedPDF = nil }
        } message: {
            Text("Escríbela para que Kuki pueda leerlo. No se guarda.")
        }
        .alert("No pude leer el extracto", isPresented: Binding(get: { statementError != nil }, set: { if !$0 { statementError = nil } })) {
            Button("Entendido", role: .cancel) {}
        } message: { Text(statementError ?? "") }
        .sheet(isPresented: $askAIConsent) {
            AIConsentView {
                aiConsent = true
                askAIConsent = false
                if let t = pendingStatement { pendingStatement = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { statement = StatementJob(text: t) } }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $statement) { StatementReviewView(text: $0.text) }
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
            if now == .active { Task { await Pro.refresh(); await Auth.retryPendingDelete(); await Auth.ping(); await CloudBackup.sync() } }
            if now == .background { Store.didChange(); Task { await CloudBackup.upload() } }
        }
    }

    private func openQueued() { adding = queued; queued = nil }

    /// Arma el texto del extracto en el iPhone (sin datos personales) y lo manda a revisar.
    private func prepare(_ doc: PDFDocument) {
        guard let text = StatementReader.preparedText(pdf: doc, name: auth.user?.name) else {
            statementError = StatementError.empty.errorDescription
            return
        }
        if aiConsent { statement = StatementJob(text: text) } else { pendingStatement = text; askAIConsent = true }
    }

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
            LinearGradient(stops: [.init(color: K.bg.opacity(0), location: 0), .init(color: K.bg, location: 0.3)],
                           startPoint: .top, endPoint: .bottom)
                .opacity(quickOpen ? 0 : 1)
                .frame(height: 130)
                .offset(y: 40)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// Tocar: nuevo gasto a mano. Mantener presionado: opciones de Kuki (recibo, voz, chat).
    private var addButton: some View {
        Image(systemName: "plus")
            .font(.system(size: 26, weight: .heavy))
            .foregroundStyle(quickOpen ? K.onButton : K.inkDeep)
            .rotationEffect(.degrees(quickOpen ? 45 : 0))
            .frame(width: 66, height: 66)
            .background(quickOpen ? K.button : K.mint, in: .circle)
            .overlay(Circle().stroke(K.buttonShadow.opacity(0.25), lineWidth: 1.5))
            .shadow(color: K.mint.opacity(quickOpen ? 0 : 0.45), radius: 10, y: 4)
            .contentShape(.circle)
            .tourTarget(.plus)
            .onTapGesture { if quickOpen { closeQuick() } else { adding = AddPrefill() } }
            .onLongPressGesture(minimumDuration: 0.3) { withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { quickOpen = true } }
            .sensoryFeedback(.impact(weight: .medium), trigger: quickOpen)
            .accessibilityElement()
            .accessibilityLabel(quickOpen ? "Cerrar opciones" : "Agregar gasto")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if quickOpen { closeQuick() } else { adding = AddPrefill() } }
            .accessibilityAction(named: "Más formas de anotar") { withAnimation { quickOpen = true } }
    }

    private func closeQuick() { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { quickOpen = false } }

    /// Opciones con la cara de Kuki, encima del +, entrando en cascada.
    private var quickOptions: some View {
        let options: [(title: String, hint: String, icon: String?, color: Color, action: () -> Void)] = [
            // ponytail: "Subir extracto" salió del + (2026-12-03); el lector sigue aquí para el portal de renta (ver mvp-backlog fase 2)
            ("Foto del recibo", "Kuki lee el total por ti", "doc.text.viewfinder", K.yellow, {
                showScanner = VNDocumentCameraViewController.isSupported
                showPhotos = !showScanner
            }),
            ("Dictar por voz", "Di «18 mil de almuerzo»", "mic.fill", K.mint, { showVoice = true }),
            ("Escribirle a Kuki", "Pídeselo con tus palabras", nil, K.mintSoft, { tab = 1; focusChat = true }),
        ]
        return VStack(alignment: .trailing, spacing: 10) {
            ForEach(options.indices, id: \.self) { i in
                let o = options[i]
                Button {
                    closeQuick()
                    o.action()
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(o.title).font(.kuki(16, .heavy)).foregroundStyle(K.ink)
                            Text(o.hint).font(.kuki(12, .semibold)).foregroundStyle(K.muted)
                        }
                        Group {
                            if let icon = o.icon {
                                Image(systemName: icon).font(.system(size: 18, weight: .bold)).foregroundStyle(K.inkDeep)
                            } else {
                                Text(Pet.current.emoji).font(.system(size: 24))
                            }
                        }
                        .frame(width: 46, height: 46)
                        .background(o.color, in: .rect(cornerRadius: 15))
                    }
                    .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
                    .kukiCard(radius: 24)
                }
                .buttonStyle(.plain)
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity)
                        .animation(.spring(response: 0.35, dampingFraction: 0.7).delay(Double(options.count - 1 - i) * 0.05)),
                    removal: .opacity.animation(.easeOut(duration: 0.12))))
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 20)
        .padding(.bottom, 4)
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

struct StatementJob: Identifiable {
    let id = UUID()
    let text: String
}
