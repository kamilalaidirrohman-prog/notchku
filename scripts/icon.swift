// Gambar ikon app dari nol: muka robot NotchKu di dalam notch.
// Pakai: swift scripts/icon.swift   (hasilnya Resources/NotchKu.icns)
import AppKit

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)

    // Badan ikon: kotak 824 di kanvas 1024, ukuran standar ikon macOS.
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSColor(srgbRed: 0.16, green: 0.33, blue: 0.52, alpha: 1).setFill()
    body.fill()
    body.addClip()

    // Notch yang lagi kebuka, nempel di tepi atas.
    NSColor.black.setFill()
    NSBezierPath(roundedRect: NSRect(x: 208, y: 352, width: 608, height: 700), xRadius: 130, yRadius: 130).fill()

    // Muka robot: dua mata + senyum.
    let cyan = NSColor(srgbRed: 0.35, green: 0.9, blue: 1.0, alpha: 1)
    cyan.set()
    for x in [346.0, 566.0] {
        NSBezierPath(roundedRect: NSRect(x: x, y: 600, width: 112, height: 160), xRadius: 46, yRadius: 46).fill()
    }
    let smile = NSBezierPath()
    smile.move(to: NSPoint(x: 432, y: 512))
    smile.curve(to: NSPoint(x: 592, y: 512), controlPoint1: NSPoint(x: 470, y: 446), controlPoint2: NSPoint(x: 554, y: 446))
    smile.lineWidth = 34
    smile.lineCapStyle = .round
    smile.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let set = fm.temporaryDirectory.appendingPathComponent("NotchKu-\(UUID().uuidString).iconset")
try fm.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "Resources/NotchKu.icns"]
try p.run()
p.waitUntilExit()
try fm.removeItem(at: set)
exit(p.terminationStatus)
