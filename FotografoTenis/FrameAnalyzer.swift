import Vision
import CoreVideo
import CoreGraphics

/// Roda o Vision em cada frame: pose do corpo (todo frame) e qualidade do rosto (1 a cada 3).
final class FrameAnalyzer {
    private let poseRequest = VNDetectHumanBodyPoseRequest()
    private let faceRequest = VNDetectFaceCaptureQualityRequest()
    private var frameCount = 0
    private var lastFaceQuality: Float?

    func analyze(_ pb: CVPixelBuffer, time: Double) -> FrameObservation {
        frameCount += 1
        let size = CGSize(width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb))
        let handler = VNImageRequestHandler(cvPixelBuffer: pb, orientation: .up, options: [:])
        let doFace = frameCount % 3 == 0
        var requests: [VNRequest] = [poseRequest]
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
