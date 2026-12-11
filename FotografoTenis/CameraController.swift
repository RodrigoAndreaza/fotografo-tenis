import AVFoundation
import UIKit

/// Sessão de câmera: preview para análise + saída de foto com zero shutter lag
/// e exposição manual (obturador rápido fixo, ISO ajustado em malha fechada).
final class CameraController: NSObject {
    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "camera.session")
    let videoQueue = DispatchQueue(label: "camera.video", qos: .userInitiated)
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var device: AVCaptureDevice?
    private var exposureTimer: DispatchSourceTimer?
    private var shutterSeconds: Double = 1.0 / 1000.0
    /// Orientação escolhida na interface: 0 = paisagem (botão lateral à direita),
    /// 90 = retrato, 180 = paisagem invertida. Os quadros de análise e de vídeo continuam
    /// sempre na posição do sensor (como na versão que funcionava); a rotação é aplicada
    /// por software (Vision e vídeo) e na foto no momento do disparo.
    private var _rotationAngle: CGFloat = 0
    private let angleLock = NSLock()
    var rotationAngle: CGFloat {
        angleLock.lock(); defer { angleLock.unlock() }
        return _rotationAngle
    }
    private var useHEVC = false

    private var inFlight: [Int64: PhotoContext] = [:]
    private let lock = NSLock()

    private(set) var currentISO: Float = 0

    var onFrame: ((CMSampleBuffer) -> Void)?
    private(set) var frameRate: Int = 30
    var onPhoto: ((Data, PhotoContext) -> Void)?

    func configure(completion: @escaping (Bool) -> Void) {
        sessionQueue.async {
            let ok = self.configureSession()
            DispatchQueue.main.async { completion(ok) }
        }
    }

    private func configureSession() -> Bool {
        session.beginConfiguration()
        session.sessionPreset = .photo

        guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: dev),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return false
        }
        session.addInput(input)
        device = dev

        // Formato 4:3 ~1920×1440, de preferência a 60 qps, que ainda permite foto de 12 MP.
        if let f = Self.pickFormat(dev) {
            do {
                try dev.lockForConfiguration()
                dev.activeFormat = f
                let fps: Int32 = f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 59 } ? 60 : 30
                dev.activeVideoMinFrameDuration = CMTime(value: 1, timescale: fps)
                dev.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: fps)
                frameRate = Int(fps)
                dev.unlockForConfiguration()
            } catch {}
        }

        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }

        // Quadros de análise e de vídeo sempre na posição do sensor (sem girar os buffers).
        for output in [videoOutput as AVCaptureOutput, photoOutput as AVCaptureOutput] {
            if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(0) {
                c.videoRotationAngle = 0
            }
        }

        // Disparo responsivo: ZSL -> responsive capture -> fast capture (nessa ordem).
        photoOutput.maxPhotoQualityPrioritization = .balanced
        if photoOutput.isZeroShutterLagSupported { photoOutput.isZeroShutterLagEnabled = true }
        if photoOutput.isResponsiveCaptureSupported { photoOutput.isResponsiveCaptureEnabled = true }
        if photoOutput.isFastCapturePrioritizationSupported { photoOutput.isFastCapturePrioritizationEnabled = true }
        useHEVC = photoOutput.availablePhotoCodecTypes.contains(.hevc)

        session.commitConfiguration()

        // Resolução da foto: a maior até ~13 MP (12 MP no 14 Pro Max), sem entrar no modo lento de 48 MP.
        let dims = dev.activeFormat.supportedMaxPhotoDimensions
        func px(_ d: CMVideoDimensions) -> Int { Int(d.width) * Int(d.height) }
        if let best = dims.filter({ px($0) <= 13_000_000 }).max(by: { px($0) < px($1) }) ?? dims.first {
            photoOutput.maxPhotoDimensions = best
        }

        do {
            try dev.lockForConfiguration()
            if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus }
            if dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                dev.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
            dev.unlockForConfiguration()
        } catch {}
        return true
    }

    private static func pickFormat(_ dev: AVCaptureDevice) -> AVCaptureDevice.Format? {
        func px(_ d: CMVideoDimensions) -> Int { Int(d.width) * Int(d.height) }
        let candidates = dev.formats.filter { f in
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let sub = CMFormatDescriptionGetMediaSubType(f.formatDescription)
            guard sub == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange else { return false }
            guard Int(d.width) * 3 == Int(d.height) * 4 else { return false }
            guard d.width >= 1440 && d.width <= 2016 else { return false }
            guard f.supportedMaxPhotoDimensions.contains(where: { px($0) >= 11_000_000 }) else { return false }
            return f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 30 }
        }
        func rank(_ f: AVCaptureDevice.Format) -> Int {
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let sixty = f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 59 }
            return (sixty ? 10_000 : 0) + Int(d.width)
        }
        return candidates.max { rank($0) < rank($1) }
    }

    func start() {
        sessionQueue.async {
            if !self.session.isRunning { self.session.startRunning() }
            self.startExposureLoop()
        }
    }

    func stop() {
        sessionQueue.async {
            self.exposureTimer?.cancel()
            self.exposureTimer = nil
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    /// Registra a orientação da interface. Não mexe nas conexões da câmera: a análise
    /// usa `rotationAngle` para orientar o Vision e a foto recebe a rotação no disparo.
    func setRotation(_ angle: CGFloat) {
        angleLock.lock()
        _rotationAngle = angle
        angleLock.unlock()
    }

    func setShutter(_ seconds: Double) {
        sessionQueue.async { self.shutterSeconds = seconds }
    }

    // MARK: Exposição manual

    private func startExposureLoop() {
        guard exposureTimer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: sessionQueue)
        t.schedule(deadline: .now() + 1.0, repeating: 0.4)
        t.setEventHandler { [weak self] in self?.adjustExposure() }
        t.resume()
        exposureTimer = t
    }

    /// Mantém o obturador fixo e corrige o ISO pelo desvio do fotômetro (EV).
    private func adjustExposure() {
        guard let d = device else { return }
        let fmt = d.activeFormat
        let minD = CMTimeGetSeconds(fmt.minExposureDuration)
        let maxD = CMTimeGetSeconds(fmt.maxExposureDuration)
        let target = min(max(shutterSeconds, minD), maxD)

        var iso: Float
        if d.exposureMode == .custom {
            iso = d.iso
            let offset = d.exposureTargetOffset
            if abs(offset) > 0.12 { iso *= powf(2, -offset * 0.7) }
            // obturador mudou nos ajustes: compensa
            let current = CMTimeGetSeconds(d.exposureDuration)
            if current > 0, abs(current - target) / target > 0.05 {
                iso *= Float(current / target)
            }
        } else {
            let auto = CMTimeGetSeconds(d.exposureDuration)
            iso = d.iso * Float(max(auto, 1e-5) / target)
        }
        iso = min(max(iso, fmt.minISO), fmt.maxISO)

        do {
            try d.lockForConfiguration()
            d.setExposureModeCustom(duration: CMTime(seconds: target, preferredTimescale: 1_000_000),
                                    iso: iso, completionHandler: nil)
            d.unlockForConfiguration()
            currentISO = iso
        } catch {}
    }

    /// Ponto de foco em coordenadas normalizadas com origem em cima à esquerda.
    func setPointOfInterest(_ p: CGPoint) {
        sessionQueue.async {
            guard let d = self.device, d.isFocusPointOfInterestSupported else { return }
            do {
                try d.lockForConfiguration()
                // O ponto vem nas coordenadas da imagem já girada; o sensor usa a paisagem original.
                let q: CGPoint
                switch Int(self.rotationAngle) {
                case 90: q = CGPoint(x: p.y, y: 1 - p.x)
                case 180: q = CGPoint(x: 1 - p.x, y: 1 - p.y)
                case 270: q = CGPoint(x: 1 - p.y, y: p.x)
                default: q = p
                }
                d.focusPointOfInterest = CGPoint(x: min(max(q.x, 0), 1), y: min(max(q.y, 0), 1))
                if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
                d.unlockForConfiguration()
            } catch {}
        }
    }

    // MARK: Disparo

    func capture(context: PhotoContext) {
        sessionQueue.async {
            let settings: AVCapturePhotoSettings
            if self.useHEVC {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            } else {
                settings = AVCapturePhotoSettings()
            }
            settings.photoQualityPrioritization = .balanced
            settings.flashMode = .off
            settings.maxPhotoDimensions = self.photoOutput.maxPhotoDimensions
            // Foto "em pé" na orientação da sessão (vai como metadado, sem girar os pixels).
            let angle = self.rotationAngle
            if let c = self.photoOutput.connection(with: .video), c.isVideoRotationAngleSupported(angle) {
                c.videoRotationAngle = angle
            }
            self.lock.lock()
            self.inFlight[settings.uniqueID] = context
            self.lock.unlock()
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        onFrame?(sampleBuffer)
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        let uid = photo.resolvedSettings.uniqueID
        lock.lock()
        let ctx = inFlight.removeValue(forKey: uid)
        lock.unlock()
        guard error == nil, let data = photo.fileDataRepresentation(), let ctx = ctx else { return }
        onPhoto?(data, ctx)
    }
}
