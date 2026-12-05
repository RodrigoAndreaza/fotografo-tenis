import Vision
import CoreVideo
import CoreGraphics

/// Roda o Vision em cada frame: pose do corpo (todo frame) e qualidade do rosto (1 a cada 3).
final class FrameAnalyzer {
    private let poseRequest = VNDetectHumanBodyPoseRequest()
    private let faceRequest = VNDetectFaceCaptureQualityRequest()
    private var frameCount = 0
    private var lastFaceQuality: Float?
    private var stableCount = 0
    private var lastCenter: CGPoint?

    func analyze(_ pb: CVPixelBuffer, time: Double) -> FrameObservation {
        frameCount += 1
        let size = CGSize(width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb))
        let handler = VNImageRequestHandler(cvPixelBuffer: pb, orientation: .up, options: [:])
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

        if doFace { requests.append(faceRequest) }
        try? handler.perform(requests)

        // Escolhe a maior pessoa em quadro (o jogador mais próximo da câmera).
        var bestJoints: [J: CGPoint] = [:]
        var bestBox: CGRect?
        var bestArea: CGFloat = 0
        for obs in poseRequest.results ?? [] {
            guard let pts = try? obs.recognizedPoints(.all) else { continue }
            var joints: [J: CGPoint] = [:]
            for (name, p) in pts where p.confidence > 0.3 {
                joints[name] = p.location
            }
            guard joints.count >= 6 else { continue }
            let box = Self.boundingRect(Array(joints.values))
            let area = box.width * box.height
            if area > bestArea {
                bestArea = area
                bestJoints = joints
                bestBox = box
            }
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
