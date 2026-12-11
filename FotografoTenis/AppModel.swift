import SwiftUI
import Combine
import AVFoundation
import QuartzCore

final class AppModel: ObservableObject {
    let camera = CameraController()
    let store = PhotoStore()
    private let analyzer = FrameAnalyzer()
    private let engine = ScoringEngine()
    private lazy var recorder = ClipRecorder(queue: camera.videoQueue, outDir: store.folder)
    private let analysisQueue = DispatchQueue(label: "analysis", qos: .userInitiated)

    @Published var stats = LiveStats()
    @Published var cameraReady = false
    @Published var cameraDenied = false
    @Published var flash = false
    @Published var sessionShots = 0
    @Published var sessionClips = 0
    @Published var simulatedShots = 0
    /// Painel com as notas (Total, Qualidade, Momento…).
    @Published var showHUD = UserDefaults.standard.object(forKey: "showHUD") as? Bool ?? false {
        didSet { UserDefaults.standard.set(showHUD, forKey: "showHUD") }
    }
    /// Esqueleto do jogador, caixa e linhas dos terços sobre a imagem.
    @Published var showSkeleton = UserDefaults.standard.object(forKey: "showSkeleton") as? Bool ?? false {
        didSet { UserDefaults.standard.set(showSkeleton, forKey: "showSkeleton") }
    }
    /// Rotação atual da captura (0 paisagem, 90 retrato, 180 paisagem invertida).
    @Published var captureAngle: CGFloat = 0
    /// Sessão grátis chegou ao limite de fotos; a tela de venda aparece.
    @Published var freeLimitReached = false
    /// Espelho da compra única (o StoreKit fica em `Purchases`).
    @Published private(set) var unlocked = false

    // Limite do plano grátis, lido na fila de análise.
    private let freeLock = NSLock()
    private var freeUnlocked = false
    private var freeUsed = 0
    private var freeStopped = false

    @Published var armed = false {
        didSet {
            if armed && !oldValue {
                // Trava a orientação da tela enquanto a sessão estiver ativa.
                AppDelegate.lock(to: Self.mask(for: captureAngle))
                engine.resetSession()
                store.beginSession()
                freeLock.lock(); freeUsed = 0; freeStopped = false; freeLock.unlock()
                sessionShots = 0
                sessionClips = 0
                simulatedShots = 0
            } else if !armed && oldValue {
                store.endSession()
                AppDelegate.lock(to: .allButUpsideDown)
                updateOrientation()
            }
            UIApplication.shared.isIdleTimerDisabled = armed
            pushSettings()
        }
    }

    @Published var settings = EngineSettings() {
        didSet { pushSettings() }
    }

    @Published var captureMode: CaptureMode = .ambos {
        didSet {
            UserDefaults.standard.set(captureMode.rawValue, forKey: "captureMode")
            pushSettings()
        }
    }

    @Published var clipLength: Double = 4.5 {
        didSet {
            UserDefaults.standard.set(clipLength, forKey: "clipLength")
            recorder.configure(clipLength: clipLength)
        }
    }

    // Estado da fila de vídeo da câmera
    private var analysisBusy = false
    private var busySince: CFTimeInterval = 0
    private var videoActive = false
    // Estado da fila de análise
    private var frameIndex = 0
    private var lastFocusTime = 0.0

    init() {
        if let m = UserDefaults.standard.string(forKey: "captureMode"), let mode = CaptureMode(rawValue: m) {
            captureMode = mode
        }
        let len = UserDefaults.standard.double(forKey: "clipLength")
        if len >= 3 && len <= 6 { clipLength = len }

        camera.onFrame = { [weak self] sb in self?.handle(sb) }
        camera.onPhoto = { [weak self] data, ctx in self?.store.add(data: data, context: ctx) }
        recorder.configure(clipLength: clipLength)
        recorder.onClip = { [weak self] clip in
            self?.store.addClip(clip)
            DispatchQueue.main.async { self?.sessionClips += 1 }
        }
    }

    // MARK: Plano grátis

    func setUnlocked(_ v: Bool) {
        unlocked = v
        freeLock.lock(); freeUnlocked = v; freeLock.unlock()
    }

    /// Conta um disparo (ou clipe, no modo só vídeo) da sessão grátis.
    /// Ao passar do limite, encerra a sessão e pede a tela de venda.
    private func consumeFreeCapture() -> Bool {
        freeLock.lock()
        if freeUnlocked { freeLock.unlock(); return true }
        if freeUsed < Purchases.freeLimit {
            freeUsed += 1
            freeLock.unlock()
            return true
        }
        let first = !freeStopped
        freeStopped = true
        freeLock.unlock()
        if first {
            DispatchQueue.main.async {
                self.armed = false
                self.freeLimitReached = true
            }
        }
        return false
    }

    // MARK: Orientação

    /// Lê a orientação da interface e gira a câmera para ela (fora de uma sessão).
    func updateOrientation() {
        guard !armed else { return }
        let angle = Self.angle(for: AppDelegate.currentInterfaceOrientation)
        guard angle != captureAngle else { return }
        captureAngle = angle
        camera.setRotation(angle)
        recorder.setRotation(angle)
        stats = LiveStats()
    }

    static func angle(for o: UIInterfaceOrientation) -> CGFloat {
        switch o {
        case .portrait: return 90
        case .landscapeLeft: return 180
        case .portraitUpsideDown: return 270
        default: return 0   // .landscapeRight
        }
    }

    static func mask(for angle: CGFloat) -> UIInterfaceOrientationMask {
        switch Int(angle) {
        case 90: return .portrait
        case 180: return .landscapeLeft
        default: return .landscapeRight
        }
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
        let angle = Self.angle(for: AppDelegate.currentInterfaceOrientation)
        captureAngle = angle
        camera.setRotation(angle)
        recorder.setRotation(angle)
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
        let video = armed && captureMode.videos && !s.calibrationMode
        camera.videoQueue.async { self.videoActive = video }
        recorder.setActive(video)
    }

    // MARK: Fila de vídeo (cada frame): grava e entrega à análise quando ela está livre

    private func handle(_ sb: CMSampleBuffer) {
        if videoActive { recorder.append(sb) }
        // Segurança: se a análise travar por mais de 1 s, libera de novo.
        if analysisBusy && CACurrentMediaTime() - busySince > 1.0 { analysisBusy = false }
        guard !analysisBusy, let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        analysisBusy = true
        busySince = CACurrentMediaTime()
        let t = CMSampleBufferGetPresentationTimeStamp(sb).seconds
        analysisQueue.async {
            self.analyze(pb, t)
            self.camera.videoQueue.async { self.analysisBusy = false }
        }
    }

    // MARK: Fila de análise

    private func analyze(_ pb: CVPixelBuffer, _ t: Double) {
        frameIndex += 1
        if ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue,
           frameIndex % 2 == 0 {
            return
        }
        let obs = analyzer.analyze(pb, rotationAngle: camera.rotationAngle, time: t)
        let d = engine.process(obs)
        let mode = captureMode

        if d.fire && mode.photos { trigger(d) }

        if mode.videos && armed && !settings.calibrationMode {
            recorder.noteScore(time: t, total: d.breakdown.total, motion: d.breakdown.bodyMotion)
            if d.strokeEvent, mode.photos || consumeFreeCapture() {
                recorder.markEvent(time: t, category: d.breakdown.category)
            }
        }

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
        if !calibration && !consumeFreeCapture() { return }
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
