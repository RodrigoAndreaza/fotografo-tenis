import UIKit
import Photos
import ImageIO
import UniformTypeIdentifiers

/// Guarda as fotos no app, mede nitidez e faz a curadoria automática:
/// melhor foto de cada rajada, descarte de fotos tremidas e limite de N melhores
/// por sessão (com variedade de momentos). Fotos com estrela nunca são apagadas.
final class PhotoStore: ObservableObject {
    @Published private(set) var records: [PhotoRecord] = []
    @Published private(set) var discardedThisSession = 0
    @Published var keepCount: Int = 30 {
        didSet { UserDefaults.standard.set(keepCount, forKey: "keepCount"); scheduleCurate(delay: 0.3) }
    }
    @Published var clipKeepCount: Int = 10 {
        didSet { UserDefaults.standard.set(clipKeepCount, forKey: "clipKeepCount"); scheduleCurate(delay: 0.3) }
    }
    @Published var autoClean: Bool = true {
        didSet { UserDefaults.standard.set(autoClean, forKey: "autoClean"); scheduleCurate(delay: 0.3) }
    }

    private let ioQueue = DispatchQueue(label: "store.io", qos: .utility)
    private let cache = NSCache<NSString, UIImage>()
    private var curateWork: DispatchWorkItem?
    private(set) var currentSessionID: UUID?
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
        let k = UserDefaults.standard.integer(forKey: "keepCount")
        keepCount = k > 0 ? k : 30
        let ck = UserDefaults.standard.integer(forKey: "clipKeepCount")
        clipKeepCount = ck > 0 ? ck : 10
        autoClean = (UserDefaults.standard.object(forKey: "autoClean") as? Bool) ?? true
        markBestOfBurst()
    }

    func url(for r: PhotoRecord) -> URL { folder.appendingPathComponent(r.fileName) }

    func videoURL(for r: PhotoRecord) -> URL? {
        r.videoFile.map { folder.appendingPathComponent($0) }
    }

    /// Arquivo para compartilhar: o vídeo, se for clipe; senão a foto.
    func shareURL(for r: PhotoRecord) -> URL { videoURL(for: r) ?? url(for: r) }

    // MARK: Sessão

    func beginSession() {
        currentSessionID = UUID()
        discardedThisSession = 0
    }

    func endSession() {
        scheduleCurate(delay: 2.0)
    }

    var keptThisSession: Int {
        guard let s = currentSessionID else { return 0 }
        return records.filter { $0.sessionID == s && !$0.isVideo }.count
    }

    var clipsThisSession: Int {
        guard let s = currentSessionID else { return 0 }
        return records.filter { $0.sessionID == s && $0.isVideo }.count
    }

    func addClip(_ c: ClipResult) {
        let session = currentSessionID
        ioQueue.async {
            let id = UUID()
            var thumbName = "\(id.uuidString).jpg"
            var pw: Int?, ph: Int?
            if let d = c.thumbnail {
                try? d.write(to: self.folder.appendingPathComponent(thumbName))
                if let img = UIImage(data: d), let cg = img.cgImage { pw = cg.width; ph = cg.height }
            } else {
                thumbName = ""
            }
            let rec = PhotoRecord(id: id, burstID: id, fileName: thumbName, score: c.score, category: c.category,
                                  bbox: nil, date: c.eventDate, sharpness: nil, isBestOfBurst: true,
                                  sessionID: session, favorite: nil, pixelWidth: pw, pixelHeight: ph,
                                  videoFile: c.videoURL.lastPathComponent, duration: c.duration)
            DispatchQueue.main.async {
                self.records.append(rec)
                self.persist()
                self.scheduleCurate(delay: 2.0)
            }
        }
    }

    func add(data: Data, context: PhotoContext) {
        let session = currentSessionID
        ioQueue.async {
            var ext = "jpg"
            var pw: Int?, ph: Int?
            if let src = CGImageSourceCreateWithData(data as CFData, nil) {
                if let type = CGImageSourceGetType(src) as String?, type.contains("heic") || type.contains("heif") {
                    ext = "heic"
                }
                if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
                    pw = props[kCGImagePropertyPixelWidth] as? Int
                    ph = props[kCGImagePropertyPixelHeight] as? Int
                }
            }
            let name = "\(context.id.uuidString).\(ext)"
            do { try data.write(to: self.folder.appendingPathComponent(name)) } catch { return }
            let sharp = Self.sharpness(data: data, region: context.bbox)
            let rec = PhotoRecord(id: context.id, burstID: context.burstID, fileName: name,
                                  score: context.score, category: context.category, bbox: context.bbox,
                                  date: context.date, sharpness: sharp, isBestOfBurst: false,
                                  sessionID: session, favorite: nil, pixelWidth: pw, pixelHeight: ph)
            DispatchQueue.main.async {
                self.records.append(rec)
                self.markBestOfBurst()
                self.persist()
                self.scheduleCurate(delay: 2.0)
            }
        }
    }

    func toggleFavorite(_ id: UUID) {
        guard let i = records.firstIndex(where: { $0.id == id }) else { return }
        records[i].favorite = !records[i].isFavorite
        persist()
    }

    func isFavorite(_ id: UUID) -> Bool {
        records.first(where: { $0.id == id })?.isFavorite ?? false
    }

    // MARK: Curadoria

    /// Marca a foto mais nítida de cada rajada (usada quando a limpeza automática está desligada).
    private func markBestOfBurst() {
        let groups = Dictionary(grouping: records.indices, by: { records[$0].burstID })
        for (_, idxs) in groups {
            let best = idxs.max { (records[$0].sharpness ?? 0) < (records[$1].sharpness ?? 0) }
            for i in idxs { records[i].isBestOfBurst = (i == best) }
        }
    }

    /// Agrupa várias chegadas de foto numa só curadoria (não reagenda se já houver uma pendente).
    private func scheduleCurate(delay: Double) {
        if curateWork != nil && delay > 1 { return }
        curateWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            self?.curateWork = nil
            self?.curate()
        }
        curateWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
    }

    private func curate() {
        guard autoClean else { return }
        guard let session = currentSessionID ?? records.last?.sessionID else { return }
        var toDelete = Set<UUID>()
        let sessionRecs = records.filter { $0.sessionID == session && !$0.isVideo }
        let sessionClips = records.filter { $0.sessionID == session && $0.isVideo }

        // 0. Vídeos: os N melhores clipes, variando os tipos de golpe.
        if sessionClips.count > clipKeepCount {
            let keep = selectDiverse(sessionClips, count: clipKeepCount)
            for r in sessionClips where !keep.contains(r.id) && !r.isFavorite { toDelete.insert(r.id) }
        }

        // 1. Rajadas: fica só a mais nítida.
        for (_, g) in Dictionary(grouping: sessionRecs, by: { $0.burstID }) where g.count > 1 {
            guard let best = g.max(by: { ($0.sharpness ?? 0) < ($1.sharpness ?? 0) }) else { continue }
            for r in g where r.id != best.id && !r.isFavorite { toDelete.insert(r.id) }
        }

        // 2. Tremidas: bem menos nítidas que o normal da sessão.
        var remaining = sessionRecs.filter { !toDelete.contains($0.id) }
        let sharps = remaining.compactMap { $0.sharpness }.sorted()
        if sharps.count >= 6 {
            let median = sharps[sharps.count / 2]
            for r in remaining where !r.isFavorite {
                if let s = r.sharpness, s < 0.45 * median { toDelete.insert(r.id) }
            }
        }

        // 3. Limite: as N melhores, com variedade de momentos.
        remaining = remaining.filter { !toDelete.contains($0.id) }
        if remaining.count > keepCount {
            let keep = selectDiverse(remaining, count: keepCount)
            for r in remaining where !keep.contains(r.id) && !r.isFavorite { toDelete.insert(r.id) }
        }

        if !toDelete.isEmpty { delete(ids: toDelete) }
        markBestOfBurst()
    }

    /// Seleção gulosa: maior nota, penalizando tipo repetido e fotos quase iguais (mesmo tipo, < 4 s).
    private func selectDiverse(_ list: [PhotoRecord], count: Int) -> Set<UUID> {
        let median = medianSharpness(list)
        var kept = list.filter { $0.isFavorite }
        var pool = list.filter { !$0.isFavorite }
        var catCount: [MomentCategory: Int] = [:]
        for r in kept { catCount[r.category, default: 0] += 1 }
        while kept.count < count, !pool.isEmpty {
            var bestIdx = 0
            var bestVal = -Double.infinity
            for (i, r) in pool.enumerated() {
                var v = finalScore(r, median) - 0.04 * Double(catCount[r.category, default: 0])
                if kept.contains(where: { $0.category == r.category && abs($0.date.timeIntervalSince(r.date)) < 4 }) {
                    v -= 0.1
                }
                if v > bestVal { bestVal = v; bestIdx = i }
            }
            let r = pool.remove(at: bestIdx)
            kept.append(r)
            catCount[r.category, default: 0] += 1
        }
        return Set(kept.map { $0.id })
    }

    /// Apaga o que o usuário selecionou na galeria (inclusive favoritas, se selecionadas).
    func deleteSelected(_ ids: Set<UUID>) {
        delete(ids: ids, countAsDiscarded: false)
    }

    private func delete(ids: Set<UUID>, countAsDiscarded: Bool = true) {
        let victims = records.filter { ids.contains($0.id) }
        records.removeAll { ids.contains($0.id) }
        for v in victims {
            cache.removeObject(forKey: "\(v.id.uuidString)-400" as NSString)
            cache.removeObject(forKey: "\(v.id.uuidString)-2400" as NSString)
        }
        if countAsDiscarded { discardedThisSession += victims.count }
        persist()
        let files = victims.map { url(for: $0) } + victims.compactMap { videoURL(for: $0) }
        ioQueue.async { for f in files { try? FileManager.default.removeItem(at: f) } }
    }

    private func medianSharpness(_ list: [PhotoRecord]) -> Double {
        let sharps = list.compactMap { $0.sharpness }.sorted()
        return sharps.isEmpty ? 1 : max(sharps[sharps.count / 2], 1e-6)
    }

    private func persist() {
        let snapshot = records
        let url = indexURL
        ioQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) { try? data.write(to: url) }
        }
    }

    /// Ordena pela nota do fotógrafo ajustada pela nitidez relativa.
    func ranked(includeAll: Bool) -> [PhotoRecord] {
        let median = medianSharpness(records)
        let list = includeAll ? records : records.filter { $0.isBestOfBurst || $0.isFavorite }
        return list.sorted { finalScore($0, median) > finalScore($1, median) }
    }

    func finalScore(_ r: PhotoRecord, _ median: Double) -> Double {
        let f = r.sharpness.map { min(1.15, max(0.6, ($0 / median).squareRoot())) } ?? 1
        return r.score * f
    }

    func deleteAll() {
        let victims = records.filter { !$0.isFavorite }
        let files = victims.map { url(for: $0) } + victims.compactMap { videoURL(for: $0) }
        records.removeAll { !$0.isFavorite }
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
        // Imagens grandes não ficam no cache (memória); miniaturas sim.
        if let img = img, maxPixel <= 1600 { cache.setObject(img, forKey: key) }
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

    // MARK: Recorte

    /// Foto em resolução total, já "em pé" (orientação aplicada), com escala 1 (pontos = pixels).
    func loadUpright(_ r: PhotoRecord) -> UIImage? {
        guard let img = UIImage(contentsOfFile: url(for: r).path) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: img.size, format: format).image { _ in
            img.draw(in: CGRect(origin: .zero, size: img.size))
        }
    }

    /// Recorte sugerido (em pixels da imagem) centrado no jogador, na proporção pedida (largura/altura).
    func suggestedCropRect(_ r: PhotoRecord, imageSize: CGSize, aspect: CGFloat = 4.0 / 5.0) -> CGRect {
        let W = imageSize.width, H = imageSize.height
        let b = r.bbox ?? CGRect(x: 0.3, y: 0.1, width: 0.4, height: 0.8)
        let bx = b.minX * W, by = b.minY * H, bw = b.width * W, bh = b.height * H
        var ch = min(H, bh * 1.3)
        var cw = ch * aspect
        if cw > W { cw = W; ch = min(H, cw / aspect) }
        if cw < bw * 1.1 { cw = min(W, bw * 1.1); ch = min(H, cw / aspect) }
        var x = bx + bw / 2 - cw / 2
        var y = by - (ch - bh) * 0.45
        x = min(max(0, x), W - cw)
        y = min(max(0, y), H - ch)
        return CGRect(x: x, y: y, width: cw, height: ch)
    }

    func croppedImage(_ r: PhotoRecord) -> UIImage? {
        guard let up = loadUpright(r), let cg = up.cgImage else { return nil }
        let rect = suggestedCropRect(r, imageSize: up.size).integral
        guard let c = cg.cropping(to: rect) else { return nil }
        return UIImage(cgImage: c)
    }

    // MARK: Exportar para Fotos

    func exportToPhotos(_ r: PhotoRecord, cropped: Bool, completion: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let data: Data?
            if cropped {
                data = self.croppedImage(r)?.jpegData(compressionQuality: 0.95)
            } else {
                data = try? Data(contentsOf: self.url(for: r))
            }
            self.saveToPhotos(data, completion: completion)
        }
    }

    /// Salva exatamente a região escolhida no editor (em pixels da imagem em pé).
    func exportCrop(image: UIImage, rect: CGRect, completion: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var data: Data?
            if let cg = image.cgImage {
                let bounds = CGRect(x: 0, y: 0, width: cg.width, height: cg.height)
                let r = rect.integral.intersection(bounds)
                if !r.isNull, r.width > 10, r.height > 10, let c = cg.cropping(to: r) {
                    data = UIImage(cgImage: c).jpegData(compressionQuality: 0.95)
                }
            }
            self.saveToPhotos(data, completion: completion)
        }
    }

    func exportVideo(_ r: PhotoRecord, completion: @escaping (Bool) -> Void) {
        guard let v = videoURL(for: r) else { completion(false); return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: v)
            }, completionHandler: { ok, _ in
                DispatchQueue.main.async { completion(ok) }
            })
        }
    }

    private func saveToPhotos(_ data: Data?, completion: @escaping (Bool) -> Void) {
        guard let d = data else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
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
