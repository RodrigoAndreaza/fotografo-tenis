import Foundation
import CoreGraphics

struct EngineDecision {
    var fire: Bool
    var burst: Int
    var breakdown: ScoreBreakdown
    /// Caixa do corpo (com folga para cabeça/pés), origem em cima à esquerda.
    var bboxTopLeft: CGRect?
    /// Ponto de foco sugerido, origem em cima à esquerda.
    var focusPoint: CGPoint?
    /// Início de um golpe (para o clipe de vídeo).
    var strokeEvent: Bool = false
}

/// O "fotógrafo": aplica regras de fotografia a cada frame, gera uma nota
/// e decide quando disparar (pico da nota, ou antecipação no golpe).
final class ScoringEngine {
    private let lock = NSLock()
    private var _settings = EngineSettings()
    var settings: EngineSettings {
        get { lock.lock(); defer { lock.unlock() }; return _settings }
        set { lock.lock(); _settings = newValue; lock.unlock() }
    }

    private var prev: FrameObservation?
    private var speedEMA: Double = 0
    private var prevSpeedEMA: Double = 0
    private var bodyVX: Double = 0
    private var scoreHist: [Double] = []
    private var lastFire: Double = -100
    private var categoryCounts: [MomentCategory: Int] = [:]
    private var pendingReset = false
    private var prevSpeedNorm: Double = 0
    private var prevServe: Double = 0
    private var lastStroke: Double = -100

    /// Chamado ao iniciar uma sessão (aplicado no próximo frame, na fila de vídeo).
    func resetSession() {
        lock.lock(); pendingReset = true; lock.unlock()
    }

    private func threshold(at t: Double, category: MomentCategory, base: Double) -> Double {
        let since = t - lastFire
        // Depois de um disparo, fica mais exigente por 3 s.
        let cooldown = since < 3 ? 0.25 * (1 - since / 3) : 0
        // Quanto mais fotos de um tipo, mais exigente com esse tipo (variedade).
        let diversity = min(0.2, 0.03 * Double(categoryCounts[category, default: 0]))
        return min(0.98, base + cooldown + diversity)
    }

    func process(_ o: FrameObservation) -> EngineDecision {
        let s = settings
        lock.lock()
        if pendingReset {
            pendingReset = false
            categoryCounts = [:]
            lastFire = -100
            lastStroke = -100
            scoreHist = []
        }
        lock.unlock()

        defer { prev = o }

        guard o.joints.count >= 6, let box = o.bodyBox, o.imageSize.height > 0 else {
            speedEMA *= 0.7
            prevSpeedEMA = speedEMA
            pushScore(0)
            var b = ScoreBreakdown()
            b.threshold = threshold(at: o.time, category: .geral, base: s.baseThreshold)
            return EngineDecision(fire: false, burst: 0, breakdown: b, bboxTopLeft: nil, focusPoint: nil)
        }

        // Unidades isotrópicas: x escalado pela proporção da imagem.
        let aspect = Double(o.imageSize.width / o.imageSize.height)
        func P(_ j: J) -> CGPoint? {
            guard let p = o.joints[j] else { return nil }
            return CGPoint(x: Double(p.x) * aspect, y: Double(p.y))
        }
        func prevP(_ j: J) -> CGPoint? {
            guard let p = prev?.joints[j] else { return nil }
            return CGPoint(x: Double(p.x) * aspect, y: Double(p.y))
        }

        // Escala do corpo: comprimento do tronco.
        var L = 0.25
        if let n = P(.neck), let r = P(.root) {
            L = max(dist(n, r), 0.04)
        } else if let sh = P(.leftShoulder) ?? P(.rightShoulder), let hp = P(.leftHip) ?? P(.rightHip) {
            L = max(dist(sh, hp), 0.04)
        }

        // Centro do corpo (coordenadas normalizadas do Vision).
        let center: CGPoint
        if let n = o.joints[.neck], let r = o.joints[.root] {
            center = CGPoint(x: (n.x + r.x) / 2, y: (n.y + r.y) / 2)
        } else {
            center = CGPoint(x: box.midX, y: box.midY)
        }

        // --- Velocidades ---
        var wristSpeed = 0.0
        var dt = 0.0
        if let p = prev { dt = o.time - p.time }
        if dt > 0, dt < 0.5 {
            for j in [J.leftWrist, J.rightWrist] {
                if let a = P(j), let b = prevP(j) {
                    wristSpeed = max(wristSpeed, dist(a, b) / dt / L)
                }
            }
            if let p = prev, let pb = p.bodyBox {
                let pc: CGPoint
                if let n = p.joints[.neck], let r = p.joints[.root] {
                    pc = CGPoint(x: (n.x + r.x) / 2, y: (n.y + r.y) / 2)
                } else {
                    pc = CGPoint(x: pb.midX, y: pb.midY)
                }
                let vx = Double(center.x - pc.x) / dt
                bodyVX = 0.7 * bodyVX + 0.3 * vx
            }
        }
        prevSpeedEMA = speedEMA
        speedEMA = 0.5 * speedEMA + 0.5 * wristSpeed
        let speedNorm = clamp01(speedEMA * s.actionSensitivity / 12.0)       // ~12 troncos/s = golpe forte
        let bodyMotion = clamp01(abs(bodyVX) * aspect / L / 3.0)               // ~3 troncos/s = corrida

        // --- Extensão do braço (momento decisivo do golpe) ---
        func armExt(_ sh: J, _ el: J, _ wr: J) -> Double {
            guard let a = P(sh), let b = P(el), let c = P(wr) else { return 0 }
            let seg = dist(a, b) + dist(b, c)
            guard seg > 0 else { return 0 }
            let straight = dist(a, c) / seg
            let reach = clamp01(dist(a, c) / (L * 1.2))
            return clamp01((straight - 0.75) / 0.25) * reach
        }
        let ext = max(armExt(.leftShoulder, .leftElbow, .leftWrist),
                      armExt(.rightShoulder, .rightElbow, .rightWrist))

        // --- Saque: punho acima da cabeça ---
        var serve = 0.0
        if let head = P(.nose) ?? P(.neck) {
            let wy = max(P(.leftWrist)?.y ?? -1, P(.rightWrist)?.y ?? -1)
            if wy > -1 { serve = clamp01((Double(wy) - Double(head.y)) / (0.6 * L)) }
        }

        // --- Corpo inteiro em quadro, sem cortes nas bordas ---
        let keyJoints: [J] = [.leftWrist, .rightWrist, .leftElbow, .rightElbow,
                              .leftAnkle, .rightAnkle, .leftKnee, .rightKnee, .nose]
        let present = Double(keyJoints.filter { o.joints[$0] != nil }.count) / Double(keyJoints.count)
        let headPad = box.height * 0.18, footPad = box.height * 0.06
        let eb = CGRect(x: box.minX - box.width * 0.08, y: box.minY - footPad,
                        width: box.width * 1.16, height: box.height + headPad + footPad)
        let edge: CGFloat = 0.015
        var borderHits = 0
        if eb.minX < edge { borderHits += 1 }
        if eb.maxX > 1 - edge { borderHits += 1 }
        if eb.minY < edge { borderHits += 1 }
        if eb.maxY > 1 - edge { borderHits += 1 }
        let completeness = present * (borderHits == 0 ? 1 : (borderHits == 1 ? 0.6 : 0.3))

        // --- Tamanho do sujeito (resolução disponível para o recorte) ---
        let h = Double(eb.height)
        let size: Double
        if h < 0.2 { size = h / 0.2 * 0.5 }
        else if h < 0.35 { size = 0.5 + (h - 0.2) / 0.15 * 0.5 }
        else if h <= 0.85 { size = 1 }
        else { size = clamp01(1 - (h - 0.85) / 0.15) }

        // --- Composição: terços, espaço à frente, cabeça no terço superior ---
        let cx = Double(center.x)
        let thirds = clamp01(1 - min(abs(cx - 1.0 / 3.0), abs(cx - 2.0 / 3.0)) / (1.0 / 6.0))
        var dir = 0.0
        if abs(bodyVX) > 0.05 {
            dir = bodyVX > 0 ? 1 : -1
        } else if let nose = P(.nose), let neck = P(.neck) {
            let dx = Double(nose.x - neck.x)
            if abs(dx) > 0.15 * L { dir = dx > 0 ? 1 : -1 }
        }
        let lead: Double
        if dir == 0 { lead = 0.7 } else {
            let space = dir > 0 ? 1 - cx : cx
            lead = clamp01((space - 0.35) / 0.25)
        }
        var headScore = 0.6
        if let nose = o.joints[.nose] {
            headScore = clamp01(1 - abs((1 - Double(nose.y)) - 0.3) / 0.3)
        }
        let composition = 0.45 * thirds + 0.35 * lead + 0.2 * headScore

        // --- Rosto ---
        let face = o.faceQuality.map { clamp01((Double($0) - 0.2) / 0.5) } ?? 0

        // --- Risco de borrão: deslocamento do punho durante a exposição (px na foto de 12 MP) ---
        let blurPx = speedEMA * L * 3024 * s.shutter
        let blurPenalty = clamp01((blurPx - 6) / 20)

        // --- Tipo de momento ---
        let category: MomentCategory
        if serve > 0.6 && ext > 0.35 { category = .saque }
        else if speedNorm > 0.45 { category = .acao }
        else if bodyMotion > 0.5 { category = .movimento }
        else if face > 0.4 { category = .expressao }
        else { category = .geral }

        let moment: Double
        switch category {
        case .saque: moment = 0.6 * serve + 0.4 * ext
        case .acao: moment = 0.55 * speedNorm + 0.45 * ext
        case .movimento: moment = 0.6 * bodyMotion + 0.4 * face
        case .expressao: moment = face
        case .geral: moment = 0.3 * face
        }

        let quality = 0.3 * composition + 0.4 * completeness + 0.3 * size
        let total = (0.45 * quality + 0.55 * moment) * (1 - 0.6 * blurPenalty)
        pushScore(total)

        // --- Decisão de disparo ---
        let T = threshold(at: o.time, category: category, base: s.baseThreshold)
        var fire = false
        var burst = 1
        if s.armed && o.time - lastFire > 1.2 && quality > 0.4 {
            switch category {
            case .acao:
                // Antecipação: dispara na subida da velocidade do punho, antes do impacto.
                if speedEMA > prevSpeedEMA && total > T { fire = true; burst = s.burstCount }
            case .saque:
                if total > T { fire = true; burst = s.burstCount }
            default:
                // Momentos calmos: dispara no pico da nota.
                let n = scoreHist.count
                if n >= 3 {
                    let a = scoreHist[n - 3], b = scoreHist[n - 2], c = scoreHist[n - 1]
                    if b > T && b >= a && b > c { fire = true; burst = 1 }
                }
            }
        }
        if fire {
            lastFire = o.time
            categoryCounts[category, default: 0] += 1
        }

        // Evento de golpe para vídeo: punho acelerando além do limiar, ou saque armado.
        var stroke = false
        if s.armed && o.time - lastStroke > 2.0 && completeness > 0.3 {
            let swing = speedNorm > 0.45 && prevSpeedNorm <= 0.45
            let serveUp = serve > 0.7 && ext > 0.35 && prevServe <= 0.7
            if swing || serveUp {
                stroke = true
                lastStroke = o.time
            }
        }
        prevSpeedNorm = speedNorm
        prevServe = serve

        var br = ScoreBreakdown()
        br.composition = composition
        br.completeness = completeness
        br.size = size
        br.face = face
        br.extensionScore = ext
        br.speed = speedNorm
        br.serve = serve
        br.bodyMotion = bodyMotion
        br.blurPenalty = blurPenalty
        br.quality = quality
        br.moment = moment
        br.total = total
        br.threshold = T
        br.category = category
        br.hasSubject = true

        let x0 = max(0, eb.minX), x1 = min(1, eb.maxX)
        let y0 = max(0, 1 - eb.maxY), y1 = min(1, 1 - eb.minY)
        let tl = CGRect(x: x0, y: y0, width: max(0, x1 - x0), height: max(0, y1 - y0))
        let focus = CGPoint(x: center.x, y: 1 - center.y)

        return EngineDecision(fire: fire, burst: burst, breakdown: br, bboxTopLeft: tl, focusPoint: focus,
                              strokeEvent: stroke)
    }

    private func pushScore(_ v: Double) {
        scoreHist.append(v)
        if scoreHist.count > 6 { scoreHist.removeFirst() }
    }
}
