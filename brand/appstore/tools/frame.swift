// Arma las capturas de la App Store (1320x2868): título arriba + pantalla.
// Uso: swiftc -O frame.swift -o frame && ./frame <carpeta brand/appstore> [ancho alto carpetaSalida]
import AppKit
import CoreText

let base = CommandLine.arguments[1]
let fontURL = URL(fileURLWithPath: "\(base)/../fonts/Nunito[wght].ttf") as CFURL
CTFontManagerRegisterFontsForURL(fontURL, .process, nil)
func nunito(_ size: CGFloat, _ weight: CGFloat = 900) -> NSFont {
    let d = (CTFontManagerCreateFontDescriptorsFromURL(fontURL) as! [CTFontDescriptor])[0]
    let v = CTFontDescriptorCreateCopyWithAttributes(d, [kCTFontVariationAttribute: [0x77676874: weight]] as CFDictionary)
    return CTFontCreateWithFontDescriptor(v, size, nil) as NSFont
}
func hex(_ h: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
}
let ink = hex(0x0B2A24), yellow = hex(0xFFD43B)

struct Slide { let file: String; let line1: String; let line2: String; let bg: NSColor; let fg: NSColor }
let slides = [
    Slide(file: "1-inicio", line1: "Sabe cuánto te queda", line2: "cada día", bg: hex(0x3FD48A), fg: ink),
    Slide(file: "2-agregar", line1: "Anota un gasto en", line2: "5 segundos", bg: hex(0xFBF4EA), fg: ink),
    Slide(file: "3-gastos-fijos", line1: "Tus suscripciones,", line2: "bajo control", bg: hex(0xC9B6FF), fg: ink),
    Slide(file: "4-tu-mes", line1: "Mira en qué se va", line2: "tu plata", bg: hex(0x9CC3FF), fg: ink),
    Slide(file: "5-metas", line1: "Metas y deudas", line2: "con un plan", bg: hex(0x8BE5B6), fg: ink),
    Slide(file: "6-kuki", line1: "Pregúntale a Kuki,", line2: "tu asistente", bg: hex(0x123F36), fg: hex(0xF4F1EA)),
    Slide(file: "7-movimientos", line1: "Todos tus gastos,", line2: "en orden", bg: hex(0xFBF4EA), fg: ink),
    Slide(file: "8-companero", line1: "Elige a tu", line2: "compañero", bg: hex(0xFFC2DD), fg: ink),
]

let args = CommandLine.arguments
let W: CGFloat = args.count > 3 ? CGFloat(Double(args[2])!) : 1320
let H: CGFloat = args.count > 3 ? CGFloat(Double(args[3])!) : 2868
let outDir = args.count > 4 ? args[4] : base
for s in slides {
    let shot = NSImage(contentsOfFile: "\(base)/raw/\(s.file).png")!
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    s.bg.setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()

    // Títulos (coordenadas con origen abajo-izquierda)
    let f = nunito(118 * W / 1320)
    let p = NSMutableParagraphStyle(); p.alignment = .center
    let a1: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: s.fg, .paragraphStyle: p]
    NSAttributedString(string: s.line1, attributes: a1).draw(in: NSRect(x: 40, y: H - 330, width: W - 80, height: 170))
    let a2: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: ink]
    let t2 = NSAttributedString(string: s.line2, attributes: a2)
    let sz = t2.size()
    let box = NSRect(x: (W - sz.width) / 2 - 34, y: H - 505, width: sz.width + 68, height: sz.height + 18)
    yellow.setFill(); NSBezierPath(roundedRect: box, xRadius: 36, yRadius: 36).fill()
    t2.draw(at: NSPoint(x: (W - sz.width) / 2, y: box.minY + 4))

    // Pantalla: escalada, centrada abajo, esquinas redondeadas y sombra suave
    let scale: CGFloat = 0.80
    let sw = W * scale, sh = H * scale
    let frame = NSRect(x: (W - sw) / 2, y: -40, width: sw, height: sh)
    let shadow = NSShadow(); shadow.shadowBlurRadius = 60; shadow.shadowOffset = NSSize(width: 0, height: -20)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    NSGraphicsContext.saveGraphicsState(); shadow.set()
    NSColor.black.setFill(); NSBezierPath(roundedRect: frame, xRadius: 110, yRadius: 110).fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: frame, xRadius: 110, yRadius: 110).addClip()
    shot.draw(in: frame)
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(outDir)/\(s.file).png"))
    print("ok \(s.file)")
}
