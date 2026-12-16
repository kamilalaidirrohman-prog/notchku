import AppKit
import PDFKit
import Testing
@testable import NotchKu

@Suite("Aksi Shelf")
struct ShelfActionTests {
    func makePDF(_ url: URL, pages: Int) {
        let doc = PDFDocument()
        for _ in 0..<pages {
            let img = NSImage(size: NSSize(width: 100, height: 140))
            img.lockFocus(); NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 100, height: 140).fill(); img.unlockFocus()
            doc.insert(PDFPage(image: img)!, at: doc.pageCount)
        }
        doc.write(to: url)
    }

    func makePNG(_ url: URL, w: Int, h: Int, transparentTop: Bool = false) throws {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.systemTeal.setFill()
        NSRect(x: 0, y: 0, width: w, height: transparentTop ? h / 2 : h).fill()
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using: .png, properties: [:])!.write(to: url)
    }

    @Test func gabungPDFUrutDanNggakNimpa() throws {
        let d = TestEnv.scratch()
        let a = d.appendingPathComponent("bab1.pdf"), b = d.appendingPathComponent("bab2.pdf")
        makePDF(a, pages: 2); makePDF(b, pages: 3)
        let out1 = try ShelfActions.mergePDFs([a, b])
        #expect(PDFDocument(url: out1)?.pageCount == 5)
        #expect(out1.lastPathComponent == "gabungan.pdf")
        let out2 = try ShelfActions.mergePDFs([a, b])
        #expect(out2.lastPathComponent == "gabungan 2.pdf")
        #expect(PDFDocument(url: a)?.pageCount == 2, "file asli nggak berubah")
    }

    @Test func gabungSatuPDFDitolak() {
        let d = TestEnv.scratch()
        let a = d.appendingPathComponent("satu.pdf")
        makePDF(a, pages: 1)
        #expect(throws: ShelfActions.ActionError.self) { try ShelfActions.mergePDFs([a]) }
    }

    @Test func kompresKecilinDanTransparanJadiPutih() throws {
        let d = TestEnv.scratch()
        let src = d.appendingPathComponent("foto.png")
        try makePNG(src, w: 4000, h: 3000, transparentTop: true)
        let r = try ShelfActions.compress([src])
        let out = try #require(r.made.first)
        #expect(out.lastPathComponent == "foto-kompres.jpg")
        let rep = try #require(NSBitmapImageRep(data: try Data(contentsOf: out)))
        #expect(max(rep.pixelsWide, rep.pixelsHigh) == 2560)
        let pixel = try #require(rep.colorAt(x: 5, y: 5)?.usingColorSpace(.deviceRGB))
        #expect(pixel.redComponent > 0.95 && pixel.greenComponent > 0.95, "area transparan harus putih, bukan hitam")
    }

    @Test func ubahKeFormatSamaDitolak() throws {
        let d = TestEnv.scratch()
        let src = d.appendingPathComponent("a.png")
        try makePNG(src, w: 50, h: 50)
        #expect(throws: ShelfActions.ActionError.self) { try ShelfActions.convert([src], to: .png) }
        let jpg = try ShelfActions.convert([src], to: .jpg)
        #expect(jpg.map(\.lastPathComponent) == ["a.jpg"])
        let pdf = try ShelfActions.convert([src, jpg[0]], to: .pdf)
        #expect(PDFDocument(url: pdf[0])?.pageCount == 2)
    }

    @Test func gambarRaksasaDitolakTanpaDibaca() throws {
        // PNG palsu: header bilang 30.000×30.000 (900 MP) tapi isinya kosong.
        let d = TestEnv.scratch()
        let url = d.appendingPathComponent("bom.png")
        var png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        var ihdr = Data("IHDR".utf8)
        func be32(_ v: UInt32) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
        ihdr += be32(30_000) + be32(30_000) + Data([8, 6, 0, 0, 0])
        png += be32(13) + ihdr + be32(0)
        try png.write(to: url)
        #expect(throws: ShelfActions.ActionError.self) { try ShelfActions.compress([url]) }
    }

    @Test func namaHasilNggakBentrok() throws {
        let d = TestEnv.scratch()
        let src = d.appendingPathComponent("x.pdf")
        try Data().write(to: d.appendingPathComponent("hasil.pdf"))
        #expect(ShelfActions.outputURL(near: src, name: "hasil", ext: "pdf").lastPathComponent == "hasil 2.pdf")
    }
}
