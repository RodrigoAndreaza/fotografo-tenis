import SwiftUI
import Combine
import AVFoundation

final class AppModel: ObservableObject {
    let camera = CameraController()
    let store = PhotoStore()
    private let analyzer = FrameAnalyzer()
    private let engine = ScoringEngine()

    @Published var stats = LiveStats()
    @Published var cameraReady = false
    @Published var cameraDenied = false
    @Published var flash = false
    @Published var sessionShots = 0
    @Published var simulatedShots = 0
    @Published var showOverlay = true

    @Published var armed = false {
        didSet {
            if armed && !oldValue {
                engine.resetSession()
                store.beginSession()
                sessionShots = 0
                simulatedShots = 0
            } else if !armed && oldValue {
                store.endSession()
            }
            UIApplication.shared.isIdleTimerDisabled = armed
            pushSettings()
        }
    }

    @Published var settings = EngineSettings() {
        didSet { pushSettings() }
    }

    // Estado da fila de vídeo
    private var frameIndex = 0
    private var lastFocusTime = 0.0

    init() {
        camera.onFrame = { [weak self] pb, time in self?.handle(pb, time) }
        camera.onPhoto = { [weak self] data, ctx in self?.store.add(data: data, context: ctx) }
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setup()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async {
                    if ok { self.setup() } else { self.cameraDenied = true }
                }
            }
        default:
            cameraDenied = true
        }
    }

    private func setup() {
        guard !cameraReady else { return }
        camera.configure { ok in
            self.cameraReady = ok
            if ok {
                self.pushSettings()
                self.camera.start()
            }
        }
    }

    private func pushSettings() {
        var s = settings
        s.armed = armed
        engine.settings = s
        camera.setShutter(s.shutter)
    }

    // MARK: Fila de vídeo (cada frame)

    private func handle(_ pb: CVPixelBuffer, _ time: CMTime) {
        frameIndex += 1
        // Aquecendo: analisa 1 frame a cada 2.
        if ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue,
           frameIndex % 2 == 0 {
            return
        }
        let t = time.seconds
        let obs = analyzer.analyze(pb, time: t)
        let d = engine.process(obs)

        if d.fire { trigger(d) }

        if let fp = d.focusPoint, t - lastFocusTime > 0.6 {
            lastFocusTime = t
            camera.setPointOfInterest(fp)
        }

        if frameIndex % 2 == 0 || d.fire {
            let s = LiveStats(breakdown: d.breakdown, joints: obs.joints, bodyBox: d.bboxTopLeft,
                              imageSize: obs.imageSize, iso: camera.currentISO)
            DispatchQueue.main.async { self.stats = s }
        }
    }

    private func trigger(_ d: EngineDecision) {
        let calibration = engine.settings.calibrationMode
        DispatchQueue.main.async {
            if calibration { self.simulatedShots += 1 } else { self.sessionShots += 1 }
            self.flash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.flash = false }
        }
        guard !calibration else { return }

        let burstID = UUID()
        let n = max(1, d.burst)
        for i in 0..<n {
            let ctx = PhotoContext(id: UUID(), burstID: burstID, score: d.breakdown.total,
                                   category: d.breakdown.category, bbox: d.bboxTopLeft, date: Date())
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.07 * Double(i)) {
                self.camera.capture(context: ctx)
            }
        }
    }
}
