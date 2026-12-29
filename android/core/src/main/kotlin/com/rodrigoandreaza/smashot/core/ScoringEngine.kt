package com.rodrigoandreaza.smashot.core

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * O "fotógrafo": aplica regras de fotografia a cada quadro, gera uma nota
 * e decide quando disparar (pico da nota, ou antecipação no golpe).
 * Tradução direta do ScoringEngine do app de iPhone.
 */
class ScoringEngine {
    @Volatile
    var settings: EngineSettings = EngineSettings()

    @Volatile
    private var pendingReset = false

    private var prev: FrameObservation? = null
    private var speedEMA = 0.0
    private var prevSpeedEMA = 0.0
    private var bodyVX = 0.0
    private val scoreHist = ArrayDeque<Double>()
    private var lastFire = -100.0
    private val categoryCounts = HashMap<MomentCategory, Int>()
    private var prevSpeedNorm = 0.0
    private var prevServe = 0.0
    private var lastStroke = -100.0

    /** Chamado ao iniciar uma sessão (aplicado no próximo quadro). */
    fun resetSession() {
        pendingReset = true
    }

    private fun threshold(t: Double, category: MomentCategory, base: Double): Double {
        val since = t - lastFire
        // Depois de um disparo, fica mais exigente por 3 s.
        val cooldown = if (since < 3) 0.25 * (1 - since / 3) else 0.0
        // Quanto mais fotos de um tipo, mais exigente com esse tipo (variedade).
        val diversity = min(0.2, 0.03 * (categoryCounts[category] ?: 0))
        return min(0.98, base + cooldown + diversity)
    }

    fun process(o: FrameObservation): EngineDecision {
        val s = settings
        if (pendingReset) {
            pendingReset = false
            categoryCounts.clear()
            lastFire = -100.0
            lastStroke = -100.0
            scoreHist.clear()
        }
        try {
            return decide(o, s)
        } finally {
            prev = o
        }
    }

    private fun decide(o: FrameObservation, s: EngineSettings): EngineDecision {
        val box = o.bodyBox
        if (o.joints.size < 6 || box == null || o.imageHeight <= 0) {
            speedEMA *= 0.7
            prevSpeedEMA = speedEMA
            pushScore(0.0)
            val b = ScoreBreakdown(threshold = threshold(o.time, MomentCategory.GERAL, s.baseThreshold))
            return EngineDecision(false, 0, b, null, null)
        }

        // Unidades isotrópicas: x escalado pela proporção da imagem.
        val aspect = o.imageWidth / o.imageHeight
        fun p(j: Joint): Pt? = o.joints[j]?.let { Pt(it.x * aspect, it.y) }
        fun prevP(j: Joint): Pt? = prev?.joints?.get(j)?.let { Pt(it.x * aspect, it.y) }

        // Escala do corpo: comprimento do tronco.
        var l = 0.25
        val n0 = p(Joint.NECK)
        val r0 = p(Joint.ROOT)
        if (n0 != null && r0 != null) {
            l = max(dist(n0, r0), 0.04)
        } else {
            val sh = p(Joint.LEFT_SHOULDER) ?: p(Joint.RIGHT_SHOULDER)
            val hp = p(Joint.LEFT_HIP) ?: p(Joint.RIGHT_HIP)
            if (sh != null && hp != null) l = max(dist(sh, hp), 0.04)
        }

        // Centro do corpo (coordenadas normalizadas).
        fun centerOf(ob: FrameObservation, bx: Box): Pt {
            val n = ob.joints[Joint.NECK]
            val r = ob.joints[Joint.ROOT]
            return if (n != null && r != null) Pt((n.x + r.x) / 2, (n.y + r.y) / 2) else Pt(bx.midX, bx.midY)
        }
        val center = centerOf(o, box)

        // --- Velocidades ---
        var wristSpeed = 0.0
        val pv = prev
        val dt = if (pv != null) o.time - pv.time else 0.0
        if (dt > 0 && dt < 0.5) {
            for (j in listOf(Joint.LEFT_WRIST, Joint.RIGHT_WRIST)) {
                val a = p(j)
                val b = prevP(j)
                if (a != null && b != null) wristSpeed = max(wristSpeed, dist(a, b) / dt / l)
            }
            val pb = pv?.bodyBox
            if (pv != null && pb != null) {
                val pc = centerOf(pv, pb)
                val vx = (center.x - pc.x) / dt
                bodyVX = 0.7 * bodyVX + 0.3 * vx
            }
        }
        prevSpeedEMA = speedEMA
        speedEMA = 0.5 * speedEMA + 0.5 * wristSpeed
        val speedNorm = clamp01(speedEMA * s.actionSensitivity / 12.0)   // ~12 troncos/s = golpe forte
        val bodyMotion = clamp01(abs(bodyVX) * aspect / l / 3.0)          // ~3 troncos/s = corrida

        // --- Extensão do braço (momento decisivo do golpe) ---
        fun armExt(sh: Joint, el: Joint, wr: Joint): Double {
            val a = p(sh) ?: return 0.0
            val b = p(el) ?: return 0.0
            val c = p(wr) ?: return 0.0
            val seg = dist(a, b) + dist(b, c)
            if (seg <= 0) return 0.0
            val straight = dist(a, c) / seg
            val reach = clamp01(dist(a, c) / (l * 1.2))
            return clamp01((straight - 0.75) / 0.25) * reach
        }
        val ext = max(
            armExt(Joint.LEFT_SHOULDER, Joint.LEFT_ELBOW, Joint.LEFT_WRIST),
            armExt(Joint.RIGHT_SHOULDER, Joint.RIGHT_ELBOW, Joint.RIGHT_WRIST),
        )

        // --- Saque: punho acima da cabeça ---
        var serve = 0.0
        val head = p(Joint.NOSE) ?: p(Joint.NECK)
        if (head != null) {
            val wy = max(p(Joint.LEFT_WRIST)?.y ?: -1.0, p(Joint.RIGHT_WRIST)?.y ?: -1.0)
            if (wy > -1) serve = clamp01((wy - head.y) / (0.6 * l))
        }

        // --- Corpo inteiro em quadro, sem cortes nas bordas ---
        val keyJoints = listOf(
            Joint.LEFT_WRIST, Joint.RIGHT_WRIST, Joint.LEFT_ELBOW, Joint.RIGHT_ELBOW,
            Joint.LEFT_ANKLE, Joint.RIGHT_ANKLE, Joint.LEFT_KNEE, Joint.RIGHT_KNEE, Joint.NOSE,
        )
        val present = keyJoints.count { it in o.joints }.toDouble() / keyJoints.size
        val headPad = box.height * 0.18
        val footPad = box.height * 0.06
        val eb = Box(box.minX - box.width * 0.08, box.minY - footPad, box.width * 1.16, box.height + headPad + footPad)
        val edge = 0.015
        var borderHits = 0
        if (eb.minX < edge) borderHits++
        if (eb.maxX > 1 - edge) borderHits++
        if (eb.minY < edge) borderHits++
        if (eb.maxY > 1 - edge) borderHits++
        val completeness = present * when (borderHits) { 0 -> 1.0; 1 -> 0.6; else -> 0.3 }

        // --- Tamanho do sujeito (resolução disponível para o recorte) ---
        val h = eb.height
        val size = when {
            h < 0.2 -> h / 0.2 * 0.5
            h < 0.35 -> 0.5 + (h - 0.2) / 0.15 * 0.5
            h <= 0.85 -> 1.0
            else -> clamp01(1 - (h - 0.85) / 0.15)
        }

        // --- Composição: terços, espaço à frente, cabeça no terço superior ---
        val cx = center.x
        val thirds = clamp01(1 - min(abs(cx - 1.0 / 3.0), abs(cx - 2.0 / 3.0)) / (1.0 / 6.0))
        var dir = 0.0
        if (abs(bodyVX) > 0.05) {
            dir = if (bodyVX > 0) 1.0 else -1.0
        } else {
            val nose = p(Joint.NOSE)
            val neck = p(Joint.NECK)
            if (nose != null && neck != null) {
                val dx = nose.x - neck.x
                if (abs(dx) > 0.15 * l) dir = if (dx > 0) 1.0 else -1.0
            }
        }
        val lead = if (dir == 0.0) 0.7 else {
            val space = if (dir > 0) 1 - cx else cx
            clamp01((space - 0.35) / 0.25)
        }
        var headScore = 0.6
        o.joints[Joint.NOSE]?.let { nose -> headScore = clamp01(1 - abs((1 - nose.y) - 0.3) / 0.3) }
        val composition = 0.45 * thirds + 0.35 * lead + 0.2 * headScore

        // --- Rosto ---
        val face = o.faceQuality?.let { clamp01((it - 0.2) / 0.5) } ?: 0.0

        // --- Risco de borrão: deslocamento do punho durante a exposição (px na foto de 12 MP) ---
        val blurPx = speedEMA * l * 3024 * s.shutter
        val blurPenalty = clamp01((blurPx - 6) / 20)

        // --- Tipo de momento ---
        val category = when {
            serve > 0.6 && ext > 0.35 -> MomentCategory.SAQUE
            speedNorm > 0.45 -> MomentCategory.ACAO
            bodyMotion > 0.5 -> MomentCategory.MOVIMENTO
            face > 0.4 -> MomentCategory.EXPRESSAO
            else -> MomentCategory.GERAL
        }
        val moment = when (category) {
            MomentCategory.SAQUE -> 0.6 * serve + 0.4 * ext
            MomentCategory.ACAO -> 0.55 * speedNorm + 0.45 * ext
            MomentCategory.MOVIMENTO -> 0.6 * bodyMotion + 0.4 * face
            MomentCategory.EXPRESSAO -> face
            MomentCategory.GERAL -> 0.3 * face
        }

        val quality = 0.3 * composition + 0.4 * completeness + 0.3 * size
        val total = (0.45 * quality + 0.55 * moment) * (1 - 0.6 * blurPenalty)
        pushScore(total)

        // --- Decisão de disparo ---
        val t = threshold(o.time, category, s.baseThreshold)
        var fire = false
        var burst = 1
        if (s.armed && o.time - lastFire > 1.2 && quality > 0.4) {
            when (category) {
                // Antecipação: dispara na subida da velocidade do punho, antes do impacto.
                MomentCategory.ACAO -> if (speedEMA > prevSpeedEMA && total > t) { fire = true; burst = s.burstCount }
                MomentCategory.SAQUE -> if (total > t) { fire = true; burst = s.burstCount }
                else -> {
                    // Momentos calmos: dispara no pico da nota.
                    val n = scoreHist.size
                    if (n >= 3) {
                        val a = scoreHist[n - 3]
                        val b = scoreHist[n - 2]
                        val c = scoreHist[n - 1]
                        if (b > t && b >= a && b > c) { fire = true; burst = 1 }
                    }
                }
            }
        }
        if (fire) {
            lastFire = o.time
            categoryCounts[category] = (categoryCounts[category] ?: 0) + 1
        }

        // Evento de golpe para vídeo: punho acelerando além do limiar, ou saque armado.
        var stroke = false
        if (s.armed && o.time - lastStroke > 2.0 && completeness > 0.3) {
            val swing = speedNorm > 0.45 && prevSpeedNorm <= 0.45
            val serveUp = serve > 0.7 && ext > 0.35 && prevServe <= 0.7
            if (swing || serveUp) {
                stroke = true
                lastStroke = o.time
            }
        }
        prevSpeedNorm = speedNorm
        prevServe = serve

        val br = ScoreBreakdown(
            composition = composition, completeness = completeness, size = size, face = face,
            extensionScore = ext, speed = speedNorm, serve = serve, bodyMotion = bodyMotion,
            blurPenalty = blurPenalty, quality = quality, moment = moment, total = total,
            threshold = t, category = category, hasSubject = true,
        )

        val x0 = max(0.0, eb.minX)
        val x1 = min(1.0, eb.maxX)
        val y0 = max(0.0, 1 - eb.maxY)
        val y1 = min(1.0, 1 - eb.minY)
        val tl = Box(x0, y0, max(0.0, x1 - x0), max(0.0, y1 - y0))
        val focus = Pt(center.x, 1 - center.y)
        return EngineDecision(fire, burst, br, tl, focus, stroke)
    }

    private fun pushScore(v: Double) {
        scoreHist.addLast(v)
        if (scoreHist.size > 6) scoreHist.removeFirst()
    }
}
