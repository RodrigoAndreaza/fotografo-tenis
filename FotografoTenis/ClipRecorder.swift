import AVFoundation
import UIKit

struct ClipResult {
    let videoURL: URL
    let thumbnail: Data?
    let duration: Double
    let score: Double
    let category: MomentCategory
    let eventDate: Date
}

/// "Cinegrafista": grava continuamente em trechos de ~1 s (descartados depois de alguns segundos)
/// e, quando um golpe é detectado, junta os trechos de antes e depois num clipe.
/// Todos os métodos privados rodam na fila de vídeo da câmera.
final class ClipRecorder {
    private let queue: DispatchQueue
    private let tmpDir: URL
    private let outDir: URL
    var onClip: ((ClipResult) -> Void)?

    private final class Segment {
        let url: URL
        let writer: AVAssetWriter
        let input: AVAssetWriterInput
        let start: CMTime
        var end: CMTime
        var finished = false
        var locks = 0
        init(url: URL, writer: AVAssetWriter, input: AVAssetWriterInput, start: CMTime) {
            self.url = url; self.writer = writer; self.input = input; self.start = start; self.end = start
        }
    }

    private struct Pending {
        var start: CMTime
        var end: CMTime
        let event: CMTime
        let category: MomentCategory
        var finalizing = false
    }

    private var segments: [Segment] = []
    private var current: Segment?
    private var active = false
    private var lastPTS: CMTime = .invalid
    private var frameDuration = CMTime(value: 1, timescale: 30)
    private var pending: Pending?
    private var scores: [(t: Double, total: Double, motion: Double)] = []

    /// Orientação da sessão (0, 90, 180, 270). Os quadros chegam na posição do sensor e
    /// o vídeo recebe uma transformação para tocar em pé.
    private var rotationAngle: CGFloat = 0
    private var preRoll: Double = 3.0
    private var postRoll: Double = 1.5
    private let segmentLength: Double = 1.0

    init(queue: DispatchQueue, outDir: URL) {
        self.queue = queue
        self.outDir = outDir
        tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("segmentos", isDirectory: true)
        try? FileManager.default.removeItem(at: tmpDir)
        try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    }

    // MARK: API (qualquer fila)

    /// Duração total do clipe; ~2/3 antes do golpe (corrida e preparação) e ~1/3 depois (finalização).
    func configure(clipLength: Double) {
        queue.async {
            self.preRoll = clipLength * 0.68
            self.postRoll = clipLength - self.preRoll
        }
    }

    func setRotation(_ angle: CGFloat) {
        queue.async { self.rotationAngle = angle }
    }

    func setActive(_ a: Bool) {
        queue.async {
            guard a != self.active else { return }
            self.active = a
            if !a { self.shutdown() }
        }
    }

    func markEvent(time: Double, category: MomentCategory) {
        queue.async {
            guard self.active, self.pending == nil else { return }
            let ev = CMTime(seconds: time, preferredTimescale: 600)
            self.pending = Pending(start: ev - CMTime(seconds: self.preRoll, preferredTimescale: 600),
                                   end: ev + CMTime(seconds: self.postRoll, preferredTimescale: 600),
                                   event: ev, category: category)
        }
    }

    func noteScore(time: Double, total: Double, motion: Double) {
        queue.async {
            self.scores.append((time, total, motion))
            if let first = self.scores.first, time - first.t > 20 {
                self.scores.removeAll { time - $0.t > 15 }
            }
        }
    }

    // MARK: Fila de vídeo

    /// Chamado para cada frame da câmera, na fila de vídeo.
    func append(_ sb: CMSampleBuffer) {
        guard active, let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sb)
        if lastPTS.isValid {
            let d = pts - lastPTS
            if d.seconds > 0 && d.seconds < 0.1 { frameDuration = d }
        }
        lastPTS = pts

        if current == nil || (pts - current!.start).seconds >= segmentLength {
            rotate(at: pts, pb: pb)
        }
        if let c = current, c.input.isReadyForMoreMediaData {
            if c.input.append(sb) { c.end = pts + frameDuration }
        }

        if var p = pending, !p.finalizing, pts >= p.end {
            p.finalizing = true
            pending = p
            rotate(at: nil, pb: nil)   // fecha o trecho atual para poder montar o clipe
            tryFinalize()
        }
        prune(now: pts)
    }

    private func rotate(at pts: CMTime?, pb: CVPixelBuffer?) {
        if let c = current {
            current = nil
            finish(c)
        }
        guard let pts = pts, let pb = pb else { return }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        var ow = w, oh = h
        if w > 1920 {
            ow = 1920
            oh = Int((Double(h) * 1920.0 / Double(w)) / 2) * 2
        }
        let url = tmpDir.appendingPathComponent("\(UUID().uuidString).mp4")
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return }
        var settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: ow,
            AVVideoHeightKey: oh,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 18_000_000,
                AVVideoMaxKeyFrameIntervalKey: 30
            ]
        ]
        if ow != w { settings[AVVideoScalingModeKey] = AVVideoScalingModeResizeAspect }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = true
        input.transform = Self.transform(for: rotationAngle, width: CGFloat(ow), height: CGFloat(oh))
        guard writer.canAdd(input) else { return }
        writer.add(input)
        guard writer.startWriting() else { return }
        writer.startSession(atSourceTime: pts)
        let seg = Segment(url: url, writer: writer, input: input, start: pts)
        segments.append(seg)
        current = seg
    }

    /// Transformação de exibição (igual à que o iPhone grava nos vídeos) para cada orientação.
    static func transform(for angle: CGFloat, width w: CGFloat, height h: CGFloat) -> CGAffineTransform {
        switch Int(angle) {
        case 90: return CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
        case 180: return CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
        case 270: return CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
        default: return .identity
        }
    }

    private func finish(_ s: Segment) {
        s.input.markAsFinished()
        s.writer.finishWriting { [weak self] in
            self?.queue.async {
                s.finished = true
                self?.tryFinalize()
            }
        }
    }

    private func tryFinalize() {
        guard let p = pending, p.finalizing else { return }
        let segs = segments.filter { $0.end > p.start && $0.start < p.end }
        guard segs.allSatisfy({ $0.finished }) else { return }
        pending = nil
        guard !segs.isEmpty else { return }
        segs.forEach { $0.locks += 1 }
        let parts = segs.map { (url: $0.url, start: $0.start) }
        let start = p.start, end = p.end, event = p.event, category = p.category
        let score = clipScore(from: start.seconds, to: end.seconds)
        let outURL = outDir.appendingPathComponent("\(UUID().uuidString).mp4")

        Task.detached(priority: .utility) { [weak self] in
            let result = await ClipRecorder.compose(parts: parts, start: start, end: end, event: event, out: outURL)
            self?.queue.async {
                segs.forEach { $0.locks -= 1 }
                if let s = self { s.prune(now: s.lastPTS) }
            }
            if let r = result {
                self?.onClip?(ClipResult(videoURL: outURL, thumbnail: r.thumb, duration: r.duration,
                                         score: score, category: category, eventDate: Date()))
            }
        }
    }

    private func clipScore(from a: Double, to b: Double) -> Double {
        let w = scores.filter { $0.t >= a && $0.t <= b }
        let mt = w.map { $0.total }.max() ?? 0
        let mm = w.map { $0.motion }.max() ?? 0
        return 0.65 * mt + 0.35 * mm
    }

    private func prune(now: CMTime) {
        guard now.isValid else { return }
        let keepFrom = now.seconds - (preRoll + 1.5)
        let limit = min(keepFrom, pending?.start.seconds ?? .infinity)
        segments.removeAll { s in
            guard s.finished, s.locks == 0, s !== current else { return false }
            if s.end.seconds < limit {
                try? FileManager.default.removeItem(at: s.url)
                return true
            }
            return false
        }
    }

    private func shutdown() {
        if var p = pending, !p.finalizing {
            if lastPTS.isValid { p.end = CMTimeMinimum(p.end, lastPTS) }
            p.finalizing = true
            pending = p
        }
        if let c = current {
            current = nil
            finish(c)
        }
        tryFinalize()
        queue.asyncAfter(deadline: .now() + 20) { [weak self] in self?.cleanupIfIdle() }
    }

    private func cleanupIfIdle() {
        guard !active, pending == nil else { return }
        segments.removeAll { s in
            guard s.finished, s.locks == 0 else { return false }
            try? FileManager.default.removeItem(at: s.url)
            return true
        }
    }

    // MARK: Montagem do clipe

    static func compose(parts: [(url: URL, start: CMTime)], start: CMTime, end: CMTime,
                        event: CMTime, out: URL) async -> (thumb: Data?, duration: Double)? {
        let comp = AVMutableComposition()
        guard let track = comp.addMutableTrack(withMediaType: .video,
                                               preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        var cursor = CMTime.zero
        var actualStart: CMTime?
        for part in parts {
            let asset = AVURLAsset(url: part.url)
            guard let tracks = try? await asset.loadTracks(withMediaType: .video),
                  let vt = tracks.first,
                  let dur = try? await asset.load(.duration), dur.seconds > 0 else { continue }
            let s = CMTimeMaximum(start, part.start)
            let e = CMTimeMinimum(end, part.start + dur)
            guard e > s else { continue }
            do {
                try track.insertTimeRange(CMTimeRange(start: s - part.start, end: e - part.start), of: vt, at: cursor)
                if actualStart == nil {
                    actualStart = s
                    if let t = try? await vt.load(.preferredTransform) { track.preferredTransform = t }
                }
                cursor = cursor + (e - s)
            } catch {
                continue
            }
        }
        guard cursor.seconds > 0.5 else { return nil }
        guard let exporter = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHEVCHighestQuality) else {
            return nil
        }
        exporter.outputURL = out
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            exporter.exportAsynchronously { c.resume() }
        }
        guard exporter.status == .completed else { return nil }

        // Capa do clipe: o quadro do golpe.
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: out))
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 1440, height: 1440)
        gen.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 30)
        gen.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 30)
        let t = CMTimeMaximum(.zero, event - (actualStart ?? start))
        var thumb: Data?
        if let img = try? await gen.image(at: t) {
            thumb = UIImage(cgImage: img.image).jpegData(compressionQuality: 0.85)
        }
        return (thumb, cursor.seconds)
    }
}
