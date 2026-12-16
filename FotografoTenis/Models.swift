import Foundation
import CoreGraphics
import Vision

typealias J = VNHumanBodyPoseObservation.JointName

enum MomentCategory: String, Codable, CaseIterable {
    case acao, saque, movimento, expressao, geral

    var label: String {
        switch self {
        case .acao: return String(localized: "Golpe")
        case .saque: return String(localized: "Saque")
        case .movimento: return String(localized: "Deslocamento")
        case .expressao: return String(localized: "Expressão")
        case .geral: return String(localized: "Geral")
        }
    }
}

/// Parâmetros que o motor lê a cada frame (protegidos por lock no motor).
enum CaptureMode: String, CaseIterable, Identifiable {
    case fotos, videos, ambos
    var id: String { rawValue }
    var label: String {
        switch self {
        case .fotos: return String(localized: "Fotos")
        case .videos: return String(localized: "Vídeos")
        case .ambos: return String(localized: "Fotos + vídeos")
        }
    }
    var photos: Bool { self != .videos }
    var videos: Bool { self != .fotos }
}

struct EngineSettings {
    var armed: Bool = false
    var baseThreshold: Double = 0.62
    var actionSensitivity: Double = 1.0
    var shutter: Double = 1.0 / 1000.0
    var burstCount: Int = 3
    var calibrationMode: Bool = false
}

/// Notas de cada regra (0...1) para o HUD e para a decisão.
struct ScoreBreakdown {
    var composition: Double = 0
    var completeness: Double = 0
    var size: Double = 0
    var face: Double = 0
    var extensionScore: Double = 0
    var speed: Double = 0
    var serve: Double = 0
    var bodyMotion: Double = 0
    var blurPenalty: Double = 0
    var quality: Double = 0
    var moment: Double = 0
    var total: Double = 0
    var threshold: Double = 0.62
    var category: MomentCategory = .geral
    var hasSubject: Bool = false
}

/// Uma observação de um frame do preview.
struct FrameObservation {
    let time: Double
    /// Coordenadas normalizadas do Vision (origem embaixo à esquerda).
    let joints: [J: CGPoint]
    let bodyBox: CGRect?
    let faceQuality: Float?
    let imageSize: CGSize
}

/// Estado mostrado ao vivo na tela.
struct LiveStats {
    var breakdown = ScoreBreakdown()
    var joints: [J: CGPoint] = [:]
    /// Caixa do corpo em coordenadas normalizadas com origem em cima à esquerda.
    var bodyBox: CGRect? = nil
    var imageSize: CGSize = .zero
    var iso: Float = 0
    var updated = Date()
}

/// Contexto anexado a cada disparo.
struct PhotoContext {
    let id: UUID
    let burstID: UUID
    let score: Double
    let category: MomentCategory
    let bbox: CGRect?
    let date: Date
}

struct PhotoRecord: Codable, Identifiable, Hashable {
    let id: UUID
    let burstID: UUID
    let fileName: String
    let score: Double
    let category: MomentCategory
    let bbox: CGRect?
    let date: Date
    var sharpness: Double?
    var isBestOfBurst: Bool
    var sessionID: UUID?
    var favorite: Bool?
    var pixelWidth: Int?
    var pixelHeight: Int?
    var videoFile: String?
    var duration: Double?

    var isVideo: Bool { videoFile != nil }

    var resolutionLabel: String? {
        guard let w = pixelWidth, let h = pixelHeight else { return nil }
        return String(format: "%.1f MP · %d×%d", Double(w * h) / 1_000_000, w, h)
    }

    var isFavorite: Bool { favorite ?? false }

    static func == (a: PhotoRecord, b: PhotoRecord) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

@inline(__always) func clamp01(_ v: Double) -> Double { min(1, max(0, v)) }

@inline(__always) func dist(_ a: CGPoint, _ b: CGPoint) -> Double {
    let dx = Double(a.x - b.x), dy = Double(a.y - b.y)
    return (dx * dx + dy * dy).squareRoot()
}
