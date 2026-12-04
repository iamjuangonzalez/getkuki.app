import SwiftUI
import UIKit
import Speech
import AVFoundation
import Vision
import VisionKit

// MARK: - Lo que llega precargado a "Nuevo gasto"

struct AddPrefill: Identifiable, Equatable {
    let id = UUID()
    var amount = 0
    var title = ""
    var category: Category?
    var isIncome = false
}

// MARK: - Entender "18 mil de almuerzo" (todo en el iPhone, sin IA)

enum QuickParse {
    private static let incomeWords = ["me pagaron", "recibí", "recibi", "sueldo", "salario", "me consignaron", "me llegó", "me llego", "ingreso"]
    private static let fillers: Set<String> = ["anota", "anotar", "anótame", "anotame", "agrega", "agregar", "registra", "gasté", "gaste",
                                               "pagué", "pague", "compré", "compre", "me", "un", "una", "gasto", "pesos", "hoy", "por", "de",
                                               "en", "para", "el", "la", "los", "las", "y", "kuki", "oye"]
    private static let keywords: [(Category, [String])] = [
        (.food, ["almuerzo", "desayuno", "comida", "cena", "mercado", "rappi", "domicilio", "café", "cafe", "tinto", "restaurante", "panadería", "pan", "onces", "frutas", "d1", "ara", "éxito", "exito", "carulla", "olímpica", "jumbo"]),
        (.transport, ["uber", "taxi", "didi", "gasolina", "bus", "transmilenio", "metro", "parqueadero", "peaje", "cabify", "indriver", "sitp"]),
        (.home, ["arriendo", "luz", "agua", "gas", "internet", "administración", "administracion", "aseo", "celular"]),
        (.fun, ["cine", "fiesta", "cerveza", "trago", "bar", "concierto", "juego", "salida", "rumba"]),
        (.health, ["droguería", "drogueria", "farmacia", "médico", "medico", "medicina", "pastillas", "cita", "odontólogo"]),
        (.subscriptions, ["netflix", "spotify", "suscripción", "suscripcion", "youtube", "disney", "chatgpt", "claude"]),
    ]

    static func category(for text: String) -> Category? {
        let words = Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        return keywords.first { !words.isDisjoint(with: $0.1) }?.0
    }

    /// "Anota 18 mil de almuerzo" → 18.000 · Almuerzo · Comida. Entiende mil, lucas, k, millones y "18 mil 500".
    // ponytail: no entiende números en palabras ("dieciocho mil"); el dictado de iOS casi siempre los escribe con cifras
    static func spoken(_ text: String) -> AddPrefill {
        let lower = text.lowercased()
        let pattern = try! Regex(#"(\d+(?:[.,]\d+)*)\s*(millones|millón|millon|mil|lucas|luca|k)?(?![\p{L}\d])"#)
        var total = 0
        var run: Range<String.Index>?
        for m in lower.matches(of: pattern) {
            if let r = run {
                let gap = lower[r.upperBound..<m.range.lowerBound].trimmingCharacters(in: .whitespaces)
                if !gap.isEmpty && gap != "y" { break }
            }
            let mult: Int = switch m.output[2].substring.map(String.init) {
            case "millones", "millón", "millon": 1_000_000
            case "mil", "lucas", "luca", "k": 1_000
            default: 1
            }
            let token = String(m.output[1].substring ?? "")
            let value = mult > 1 ? (Int(money: decimal(token) * Double(mult)) ?? 0) : integer(token)
            if mult == 1, total > 0, value >= 1_000 { break }   // otro número suelto: no es parte del monto
            guard value < 1_000_000_000_000 - total else { break }   // montos absurdos: no sumar (evita desbordar)
            total += value
            run = (run?.lowerBound ?? m.range.lowerBound)..<m.range.upperBound
        }

        var title = ""
        if let run {
            let after = clean(String(lower[run.upperBound...]))
            title = after.isEmpty ? clean(String(lower[..<run.lowerBound])) : after
        } else {
            title = clean(lower)
        }
        let isIncome = incomeWords.contains { lower.contains($0) }
        return AddPrefill(amount: total, title: title.prefix(1).uppercased() + title.dropFirst(),
                          category: isIncome ? nil : category(for: lower), isIncome: isIncome)
    }

    private static func clean(_ s: String) -> String {
        s.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !fillers.contains($0) }.joined(separator: " ")
    }
    /// "18.000" / "18,000" → 18000
    private static func integer(_ t: String) -> Int { Int(t.filter(\.isNumber)) ?? 0 }
    /// "1,5" / "1.5" → 1.5 (para "1,5 millones"); "18.000" sigue siendo 18000
    private static func decimal(_ t: String) -> Double {
        if let sep = t.lastIndex(where: { $0 == "." || $0 == "," }), t.distance(from: sep, to: t.endIndex) <= 3 {
            return Double(t[..<sep].filter(\.isNumber) + "." + t[t.index(after: sep)...]) ?? 0
        }
        return Double(t.filter(\.isNumber)) ?? 0
    }

    // MARK: Recibos

    /// Lee las líneas de un recibo: busca el TOTAL (no el subtotal ni el IVA) y el nombre del negocio arriba.
    static func receipt(_ lines: [String]) -> AddPrefill {
        let money = try! Regex(#"\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?(?!\d)|\d{3,}(?:[.,]\d{2})?(?!\d)"#)
        func values(_ line: String) -> [Int] {
            line.matches(of: money).map { m -> Int in
                var t = String(line[m.range])
                if let sep = t.lastIndex(where: { $0 == "." || $0 == "," }), t.distance(from: sep, to: t.endIndex) == 3 {
                    t = String(t[..<sep])                 // quita centavos: ",00" / ".50"
                }
                return Int(t.filter(\.isNumber)) ?? 0
            }.filter { $0 >= 100 && $0 < 100_000_000 }
        }
        let lower = lines.map { $0.lowercased() }
        let skip = ["subtotal", "sub total", "iva", "impuesto", "items", "artículos", "articulos", "cambio", "efectivo recibido", "propina sugerida"]
        var total = 0
        for (i, l) in lower.enumerated() where l.contains("total") && !skip.contains(where: { l.contains($0) }) {
            let here = values(lines[i])
            total = max(total, here.max() ?? (i + 1 < lines.count ? values(lines[i + 1]).max() ?? 0 : 0))
        }
        if total == 0 {
            let noise = ["nit", "tel", "cel", "fecha", "hora", "factura", "resolución", "resolucion", "cra", "calle", "cll", "no.", "#"]
            total = lines.enumerated().filter { !noise.contains(where: lower[$0.offset].contains) }.flatMap { values($0.element) }.max() ?? 0
        }
        let notName = ["factura", "nit", "fecha", "hora", "tel", "dirección", "direccion", "régimen", "regimen", "cra", "calle", "bienvenido", "cliente"]
        let name = lines.prefix(6).first { l in
            let letters = l.filter(\.isLetter).count
            return letters >= 3 && Double(letters) / Double(max(l.count, 1)) > 0.5 && !notName.contains(where: l.lowercased().contains)
        }
        let title = name.map { String($0.trimmingCharacters(in: .whitespaces).prefix(24)).capitalized } ?? ""
        return AddPrefill(amount: total, title: title, category: category(for: title))
    }

    /// Texto de una foto, en el iPhone (Vision), de arriba hacia abajo.
    static func readReceipt(_ image: UIImage) async -> AddPrefill {
        guard let cg = image.cgImage else { return AddPrefill() }
        let lines: [String] = await withCheckedContinuation { c in
            // Vision puede llamar al cierre y además lanzar error: reanudar dos veces cierra la app
            let once = ResumeOnce(c)
            let request = VNRecognizeTextRequest { req, _ in
                let obs = (req.results as? [VNRecognizedTextObservation] ?? []).sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
                once.resume(obs.compactMap { $0.topCandidates(1).first?.string })
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["es-CO", "es-ES", "en-US"]
            request.usesLanguageCorrection = true
            DispatchQueue.global(qos: .userInitiated).async {
                do { try VNImageRequestHandler(cgImage: cg, orientation: .init(image.imageOrientation)).perform([request]) }
                catch { once.resume([]) }
            }
        }
        return receipt(lines)
    }
}

/// Reanuda una continuación una sola vez aunque la llamen varias veces.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<[String], Never>?
    init(_ c: CheckedContinuation<[String], Never>) { continuation = c }
    func resume(_ value: [String]) {
        lock.lock(); let c = continuation; continuation = nil; lock.unlock()
        c?.resume(returning: value)
    }
}

private extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

// MARK: - Dictado por voz

@MainActor @Observable
final class Dictation {
    var text = ""
    var listening = false
    var problem: String?

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "es-CO"))

    private var starting = false

    func start() async {
        // Tocar el micrófono dos veces mientras se piden permisos no debe arrancar dos veces
        guard !starting, !listening else { return }
        starting = true
        defer { starting = false }
        let speechOK = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        guard speechOK, await AVAudioApplication.requestRecordPermission() else {
            problem = "Kuki necesita permiso de micrófono y reconocimiento de voz. Actívalo en Ajustes del iPhone."
            return
        }
        guard let recognizer, recognizer.isAvailable else { problem = "El dictado no está disponible ahora."; return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true } // la voz no sale del iPhone
            let input = engine.inputNode
            input.removeTap(onBus: 0)   // instalar un segundo tap cierra la app
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in req.append(buffer) }
            engine.prepare()
            try engine.start()
            request = req
            listening = true
            task = recognizer.recognitionTask(with: req) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let done = error != nil || result?.isFinal == true
                Task { @MainActor in
                    if let text { self?.text = text }
                    if done { self?.stop() }
                }
            }
        } catch {
            problem = "No pudimos usar el micrófono."
            listening = true   // para que stop() limpie el tap y la sesión de audio aunque no alcanzó a arrancar
            stop()
        }
    }

    func stop() {
        guard listening else { return }
        listening = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

struct VoiceCaptureView: View {
    let onDone: (AddPrefill) -> Void
    @State private var dictation = Dictation()

    var body: some View {
        let parsed = QuickParse.spoken(dictation.text)
        VStack(spacing: 18) {
            SheetHeader(title: "Dicta tu gasto")
            Text(dictation.text.isEmpty ? "Di algo como «18 mil de almuerzo» o «me pagaron 2 millones»" : dictation.text)
                .font(.kuki(dictation.text.isEmpty ? 16 : 22, dictation.text.isEmpty ? .semibold : .heavy))
                .foregroundStyle(dictation.text.isEmpty ? K.muted : K.ink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 70)
                .animation(.snappy, value: dictation.text)

            Button {
                if dictation.listening { dictation.stop() } else { Task { await dictation.start() } }
            } label: {
                Image(systemName: dictation.listening ? "stop.fill" : "mic.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(K.inkDeep)
                    .frame(width: 84, height: 84)
                    .background(dictation.listening ? K.coral : K.mint, in: .circle)
                    .overlay(Circle().stroke(K.mint.opacity(0.35), lineWidth: dictation.listening ? 14 : 0).scaleEffect(1.15))
                    .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: dictation.listening)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(dictation.listening ? "Dejar de escuchar" : "Empezar a dictar")

            if let problem = dictation.problem {
                Text(problem).font(.kuki(14, .semibold)).foregroundStyle(K.coral).multilineTextAlignment(.center)
            } else if parsed.amount > 0 {
                Text([parsed.amount.money, parsed.title.isEmpty ? nil : parsed.title, parsed.isIncome ? "Ingreso" : parsed.category?.name]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.kuki(15, .bold)).foregroundStyle(K.ink)
            }

            Spacer(minLength: 0)
            Button("Continuar") { dictation.stop(); onDone(parsed) }
                .buttonStyle(PrimaryButton())
                .disabled(dictation.text.isEmpty)
                .opacity(dictation.text.isEmpty ? 0.4 : 1)
        }
        .padding(20)
        .background(K.bg)
        .presentationDetents([.medium])
        .task { await dictation.start() }
        .onDisappear { dictation.stop() }
    }
}

// MARK: - Escáner de recibos (cámara del sistema, recorta el papel solo)

struct ReceiptScanner: UIViewControllerRepresentable {
    let onScan: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onScan) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onScan: (UIImage?) -> Void
        init(_ onScan: @escaping (UIImage?) -> Void) { self.onScan = onScan }
        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            onScan(scan.pageCount > 0 ? scan.imageOfPage(at: 0) : nil)
        }
        func documentCameraViewControllerDidCancel(_ c: VNDocumentCameraViewController) { onScan(nil) }
        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFailWithError error: Error) { onScan(nil) }
    }
}
