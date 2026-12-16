import AppKit
import PDFKit
import ImageIO
import UniformTypeIdentifiers

/// Aksi cepat buat file di Shelf. File asli nggak pernah ditimpa: hasil selalu file baru.
enum ShelfActions {
    enum ImageFormat: String, CaseIterable {
        case jpg = "JPG", png = "PNG", pdf = "PDF"
    }

    struct ActionError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: Jenis file

    static func type(of url: URL) -> UTType? {
        (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
            ?? UTType(filenameExtension: url.pathExtension)
    }

    static func isPDF(_ url: URL) -> Bool { type(of: url)?.conforms(to: .pdf) ?? false }

    static func isImage(_ url: URL) -> Bool {
        guard let t = type(of: url), t.conforms(to: .image) else { return false }
        return !t.conforms(to: .pdf) // PDF kadang dianggap gambar juga
    }

    // MARK: Gabung PDF

    static func mergePDFs(_ urls: [URL]) throws -> URL {
        let pdfs = urls.filter(isPDF)
        guard pdfs.count >= 2 else { throw ActionError(message: "Pilih minimal 2 PDF") }
        let out = PDFDocument()
        for url in pdfs {
            guard let doc = PDFDocument(url: url) else {
                throw ActionError(message: "\(url.lastPathComponent) nggak bisa dibuka")
            }
            if doc.isLocked { throw ActionError(message: "\(url.lastPathComponent) dikunci password") }
            for i in 0..<doc.pageCount {
                if let page = doc.page(at: i)?.copy() as? PDFPage { out.insert(page, at: out.pageCount) }
            }
        }
        let dest = outputURL(near: pdfs[0], name: "gabungan", ext: "pdf")
        guard out.write(to: dest) else { throw ActionError(message: "Gagal nyimpan PDF gabungan") }
        return dest
    }

    // MARK: Kompres gambar

    /// Sisi terpanjang maks 2560 px, JPG kualitas 70%. Metadata (termasuk lokasi GPS) ikut dibuang.
    static func compress(_ urls: [URL]) throws -> (made: [URL], skipped: Int) {
        var made: [URL] = [], skipped = 0
        for url in urls.filter(isImage) {
            let img = try loadImage(url, maxPixel: 2560)
            let dest = outputURL(near: url, name: base(url) + "-kompres", ext: "jpg")
            try writeImage(flattened(img), to: dest, type: .jpeg, quality: 0.7)
            // Kalau malah nggak lebih kecil, nggak ada gunanya disimpan.
            if size(of: dest) >= size(of: url) {
                try? FileManager.default.removeItem(at: dest)
                skipped += 1
            } else {
                made.append(dest)
            }
        }
        return (made, skipped)
    }

    // MARK: Ubah format

    static func convert(_ urls: [URL], to format: ImageFormat) throws -> [URL] {
        var images = urls.filter(isImage)
        guard !images.isEmpty else { throw ActionError(message: "Nggak ada gambar yang dipilih") }
        // Yang udah format tujuan dilewati (nggak usah bikin salinan kembar).
        if format != .pdf {
            let target: UTType = format == .jpg ? .jpeg : .png
            images.removeAll { type(of: $0)?.conforms(to: target) ?? false }
            guard !images.isEmpty else { throw ActionError(message: "Udah format \(format.rawValue)") }
        }
        switch format {
        case .jpg:
            return try images.map { url in
                let dest = outputURL(near: url, name: base(url), ext: "jpg")
                try writeImage(flattened(try loadImage(url, maxPixel: nil)), to: dest, type: .jpeg, quality: 0.9)
                return dest
            }
        case .png:
            return try images.map { url in
                let dest = outputURL(near: url, name: base(url), ext: "png")
                try writeImage(try loadImage(url, maxPixel: nil), to: dest, type: .png, quality: nil)
                return dest
            }
        case .pdf:
            // Semua gambar yang dipilih jadi satu PDF, satu gambar per halaman.
            let doc = PDFDocument()
            for url in images {
                let cg = try loadImage(url, maxPixel: 3000)
                let ns = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                if let page = PDFPage(image: ns) { doc.insert(page, at: doc.pageCount) }
            }
            let name = images.count == 1 ? base(images[0]) : "gambar-\(images.count)-halaman"
            let dest = outputURL(near: images[0], name: name, ext: "pdf")
            guard doc.write(to: dest) else { throw ActionError(message: "Gagal nyimpan PDF") }
            return [dest]
        }
    }

    // MARK: AirDrop

    @discardableResult
    static func airDrop(_ urls: [URL]) -> Bool {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else {
            return false
        }
        NSApp.activate(ignoringOtherApps: true) // jendela AirDrop butuh app di depan
        service.perform(withItems: urls)
        return true
    }

    // MARK: Bantuan

    /// Batas ukuran gambar yang mau diproses (~200 megapiksel).
    static let maxPixels = 200_000_000

    private static func base(_ url: URL) -> String { url.deletingPathExtension().lastPathComponent }

    private static func size(of url: URL) -> Int {
        (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    }

    /// Simpan di sebelah file asli; kalau foldernya nggak bisa ditulis, ke Downloads.
    /// Nama bentrok → "nama 2", "nama 3", dst. Nggak pernah nimpa file yang udah ada.
    static func outputURL(near source: URL, name: String, ext: String) -> URL {
        var dir = source.deletingLastPathComponent()
        if !FileManager.default.isWritableFile(atPath: dir.path) {
            dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        }
        var candidate = dir.appendingPathComponent(name).appendingPathExtension(ext)
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(name) \(n)").appendingPathExtension(ext)
            n += 1
        }
        return candidate
    }

    /// Baca gambar dengan orientasi yang bener (foto iPhone), opsional diperkecil.
    private static func loadImage(_ url: URL, maxPixel: Int?) throws -> CGImage {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int else {
            throw ActionError(message: "\(url.lastPathComponent) bukan gambar yang kebaca")
        }
        // Gambar raksasa (mis. "bom" 50.000×50.000) bisa makan memori puluhan GB → tolak.
        guard w * h <= maxPixels else {
            throw ActionError(message: "\(url.lastPathComponent) kegedean (\(w)×\(h))")
        }
        let longest = max(w, h)
        let limit = min(maxPixel ?? longest, longest)
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: limit,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else {
            throw ActionError(message: "Gagal baca \(url.lastPathComponent)")
        }
        return img
    }

    /// JPG nggak punya transparan: tempel di atas latar putih biar area transparan nggak jadi hitam.
    private static func flattened(_ img: CGImage) -> CGImage {
        switch img.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return img
        default: break
        }
        guard let ctx = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return img }
        let rect = CGRect(x: 0, y: 0, width: img.width, height: img.height)
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(rect)
        ctx.draw(img, in: rect)
        return ctx.makeImage() ?? img
    }

    private static func writeImage(_ img: CGImage, to url: URL, type: UTType, quality: Double?) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw ActionError(message: "Gagal bikin file \(url.lastPathComponent)")
        }
        var props: [CFString: Any] = [:]
        if let quality { props[kCGImageDestinationLossyCompressionQuality] = quality }
        CGImageDestinationAddImage(dest, img, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            try? FileManager.default.removeItem(at: url)
            throw ActionError(message: "Gagal nyimpan \(url.lastPathComponent)")
        }
    }
}
