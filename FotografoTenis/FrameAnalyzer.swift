import Vision
import CoreVideo
import CoreGraphics
import ImageIO

/// Roda o Vision em cada frame: pose do corpo (todo frame) e qualidade do rosto (1 a cada 3).
final class FrameAnalyzer {
    private let poseRequest = VNDetectHumanBodyPoseRequest()
    private let faceRequest = VNDetectFaceCaptureQualityRequest()
    private var frameCount = 0
    private var lastFaceQuality: Float?
    private var stableCount = 0
    private var lastCenter: CGPoint?

    /// O quadro chega na posição do sensor (paisagem); `rotationAngle` diz como girá-lo
    /// para ficar em pé. O Vision devolve as coordenadas já na imagem em pé.
    func analyze(_ pb: CVPixelBuffer, rotationAngle: CGFloat, time: Double) -> FrameObservation {
        frameCount += 1
        let w = CGFloat(CVPixelBufferGetWidth(pb)), h = CGFloat(CVPixelBufferGetHeight(pb))
        let orientation: CGImagePropertyOrientation
        let size: CGSize
        switch Int(rotationAngle) {
        case 90: orientation = .right; size = CGSize(width: h, height: w)
        case 180: orientation = .down; size = CGSize(width: w, height: h)
        case 270: orientation = .left; size = CGSize(width: h, height: w)
        default: orientation = .up; size = CGSize(width: w, height: h)
        }
        let handler = VNImageRequestHandler(cvPixelBuffer: pb, orientation: orientation, options: [:])
        let doFace = frameCount % 3 == 0
        var requests: [VNRequest] = [poseRequest]
        if doFace { requests.append(faceRequest) }
        try? handler.perform(requests)

        // Escolhe a maior pessoa em quadro, descartando detecções implausíveis
        // (texturas, reflexos, padrões de tela) que geravam "esqueletos fantasmas".
        let aspect = size.height > 0 ? size.width / size.height : 4.0 / 3.0
        var bestJoints: [J: CGPoint] = [:]
        var bestBox: CGRect?
        var bestArea: CGFloat = 0
        for obs in poseRequest.results ?? [] {
            guard let pts = try? obs.recognizedPoints(.all) else { continue }
            var joints: [J: CGPoint] = [:]
            var confSum: Float = 0
            for (name, p) in pts where p.confidence > 0.3 {
                joints[name] = p.location
                confSum += p.confidence
            }
            guard joints.count >= 8 else { continue }
            guard confSum / Float(joints.count) >= 0.45 else { continue }
            let hasShoulder = joints[.leftShoulder] != nil || joints[.rightShoulder] != nil
            let hasHip = joints[.leftHip] != nil || joints[.rightHip] != nil
            guard hasShoulder && hasHip else { continue }
            let box = Self.boundingRect(Array(joints.values))
            guard box.height > 0.06 else { continue }
            let ratio = box.height / max(box.width * aspect, 0.001)
            guard ratio > 0.6 && ratio < 8 else { continue }
            let area = box.width * box.height
            if area > bestArea {
                bestArea = area
                bestJoints = joints
                bestBox = box
            }
        }

        // Só aceita quem aparece em quadros seguidos no mesmo lugar (detecção estável).
        if let b = bestBox {
            let c = CGPoint(x: b.midX, y: b.midY)
            if let lc = lastCenter, hypot(c.x - lc.x, c.y - lc.y) < 0.15 { stableCount += 1 } else { stableCount = 1 }
            lastCenter = c
        } else {
            stableCount = 0
            lastCenter = nil
        }
        if stableCount < 3 {
            bestJoints = [:]
            bestBox = nil
        }

        if doFace {
            let faces = faceRequest.results ?? []
            if let f = faces.max(by: { $0.boundingBox.width < $1.boundingBox.width }) {
                lastFaceQuality = f.faceCaptureQuality
            } else {
                lastFaceQuality = nil
            }
        }

        return FrameObservation(time: time, joints: bestJoints, bodyBox: bestBox,
                                faceQuality: bestBox == nil ? nil : lastFaceQuality, imageSize: size)
    }

    private static func boundingRect(_ pts: [CGPoint]) -> CGRect {
        var minX = CGFloat.greatestFiniteMagnitude, minY = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude, maxY = -CGFloat.greatestFiniteMagnitude
        for p in pts {
            minX = min(minX, p.x); minY = min(minY, p.y)
            maxX = max(maxX, p.x); maxY = max(maxY, p.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
