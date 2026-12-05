import UIKit
import Photos
import ImageIO
import UniformTypeIdentifiers

/// Guarda as fotos no app, mede nitidez, escolhe a melhor de cada rajada,
/// gera recorte 4:5 e exporta para a galeria do iPhone.
final class PhotoStore: ObservableObject {
    @Published private(set) var records: [PhotoRecord] = []
    private let ioQueue = DispatchQueue(label: "store.io", qos: .utility)
    private let cache = NSCache<NSString, UIImage>()
    let folder: URL
    private var indexURL: URL { folder.appendingPathComponent("index.json") }

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        folder = docs.appendingPathComponent("Fotos", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: indexURL),
           let list = try? JSONDecoder().decode([PhotoRecord].self, from: data) {
            records = list
        }
    }

    func url(for r: PhotoRecord) -> URL { folder.appendingPathComponent(r.fileName) }

    func add(data: Data, context: PhotoContext) {
        ioQueue.async {
            var ext = "jpg"
            if let src = CGImageSourceCreateWithData(data as CFData, nil),
               let type = CGImageSourceGetType(src) as String?,
               type.contains("heic") || type.contains("heif") {
                ext = "heic"
            }
            let name = "\(context.id.uuidString).\(ext)"
            do { try data.write(to: self.folder.appendingPathComponent(name)) } catch { return }
            let sharp = Self.sharpness(data: data, region: context.bbox)
            let rec = PhotoRecord(id: context.id, burstID: context.burstID, fileName: name,
                                  score: context.score, category: context.category, bbox: context.bbox,
                                  date: context.date, sharpness: sharp, isBestOfBurst: false)
            DispatchQueue.main.async {
                self.records.append(rec)
                self.curate()
                self.persist()
            }
        }
    }

    /// Em cada rajada, fica com a foto mais nítida (na região do jogador).
    private func curate() {
        let groups = Dictionary(grouping: records.indices, by: { records[$0].burstID })
        for (_, idxs) in groups {
            let best = idxs.max { (records[$0].sharpness ?? 0) < (records[$1].sharpness ?? 0) }
            for i in idxs { records[i].isBestOfBurst = (i == best) }
        }
    }

    private func persist() {
        let snapshot = records
        let url = indexURL
        ioQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) { try? data.write(to: url) }
        }
    }

    /// Ordena pela nota do fotógrafo ajustada pela nitidez relativa da sessão.
    func ranked(includeAll: Bool) -> [PhotoRecord] {
        let sharps = records.compactMap { $0.sharpness }.sorted()
        let median = sharps.isEmpty ? 1 : max(sharps[sharps.count / 2], 1e-6)
        let list = includeAll ? records : records.filter { $0.isBestOfBurst }
        return list.sorted { finalScore($0, median) > finalScore($1, median) }
    }

    func finalScore(_ r: PhotoRecord, _ median: Double) -> Double {
        let f = r.sharpness.map { min(1.15, max(0.6, ($0 / median).squareRoot())) } ?? 1
        return r.score * f
    }

    func deleteAll() {
        let files = records.map { url(for: $0) }
        records = []
        cache.removeAllObjects()
        persist()
        ioQueue.async { for f in files { try? FileManager.default.removeItem(at: f) } }
    }

    // MARK: Nitidez (variância do Laplaciano)

    static func sharpness(data: Data, region: CGRect?) -> Double {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return 0 }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 900,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard var cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return 0 }
        if let r = region, r.width > 0.02, r.height > 0.02 {
            let rect = CGRect(x: r.minX * CGFloat(cg.width), y: r.minY * CGFloat(cg.height),
                              width: r.width * CGFloat(cg.width), height: r.height * CGFloat(cg.height)).integral
            if let c = cg.cropping(to: rect) { cg = c }
        }
        let w = cg.width, h = cg.height
        guard w > 2, h > 2 else { return 0 }
        var px = [UInt8](repeating: 0, count: w * h)
        let drawn: Bool = px.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return 0 }
        var sum = 0.0, sumSq = 0.0, n = 0.0
        for y in 1..<(h - 1) {
            let row = y * w
            for x in 1..<(w - 1) {
                let i = row + x
                let v = 4.0 * Double(px[i]) - Double(px[i - 1]) - Double(px[i + 1])
                    - Double(px[i - w]) - Double(px[i + w])
                sum += v
                sumSq += v * v
                n += 1
            }
        }
        guard n > 0 else { return 0 }
        let mean = sum / n
        return sumSq / n - mean * mean
    }

    // MARK: Miniaturas

    func thumbnail(for r: PhotoRecord, maxPixel: Int) async -> UIImage? {
        let key = "\(r.id.uuidString)-\(maxPixel)" as NSString
        if let c = cache.object(forKey: key) { return c }
        let url = self.url(for: r)
        let img: UIImage? = await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                cont.resume(returning: Self.loadThumb(url: url, maxPixel: maxPixel))
            }
        }
        if let img = img { cache.setObject(img, forKey: key) }
        return img
    }

    static func loadThumb(url: URL, maxPixel: Int) -> UIImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    // MARK: Recorte 4:5 centrado no jogador

    func croppedImage(_ r: PhotoRecord) -> UIImage? {
        guard let img = UIImage(contentsOfFile: url(for: r).path) else { return nil }
        let size = img.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            img.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let cgFull = upright.cgImage else { return nil }
        let W = CGFloat(cgFull.width), H = CGFloat(cgFull.height)
        let b = r.bbox ?? CGRect(x: 0.3, y: 0.1, width: 0.4, height: 0.8)
        let bx = b.minX * W, by = b.minY * H, bw = b.width * W, bh = b.height * H

        var ch = min(H, bh * 1.3)
        var cw = ch * 4 / 5
        if cw > W { cw = W; ch = min(H, cw * 5 / 4) }
        if cw < bw * 1.1 { cw = min(W, bw * 1.1); ch = min(H, cw * 5 / 4) }
        var x = bx + bw / 2 - cw / 2
        var y = by - (ch - bh) * 0.45
        x = min(max(0, x), W - cw)
        y = min(max(0, y), H - ch)
        guard let cg = cgFull.cropping(to: CGRect(x: x, y: y, width: cw, height: ch).integral) else { return nil }
        return UIImage(cgImage: cg)
    }

    // MARK: Exportar para Fotos

    func exportToPhotos(_ r: PhotoRecord, cropped: Bool, completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            let data: Data?
            if cropped {
                data = self.croppedImage(r)?.jpegData(compressionQuality: 0.95)
            } else {
                data = try? Data(contentsOf: self.url(for: r))
            }
            guard let d = data else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: .photo, data: d, options: nil)
            }, completionHandler: { ok, _ in
                DispatchQueue.main.async { completion(ok) }
            })
        }
    }
}
