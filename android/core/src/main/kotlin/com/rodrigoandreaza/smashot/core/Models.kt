package com.rodrigoandreaza.smashot.core

import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** Ponto em coordenadas normalizadas (0…1). */
data class Pt(val x: Double, val y: Double)

/** Retângulo em coordenadas normalizadas. */
data class Box(val minX: Double, val minY: Double, val width: Double, val height: Double) {
    val maxX get() = minX + width
    val maxY get() = minY + height
    val midX get() = minX + width / 2
    val midY get() = minY + height / 2

    companion object {
        fun around(pts: Collection<Pt>): Box {
            var x0 = Double.MAX_VALUE; var y0 = Double.MAX_VALUE
            var x1 = -Double.MAX_VALUE; var y1 = -Double.MAX_VALUE
            for (p in pts) {
                x0 = min(x0, p.x); y0 = min(y0, p.y)
                x1 = max(x1, p.x); y1 = max(y1, p.y)
            }
            return Box(x0, y0, x1 - x0, y1 - y0)
        }
    }
}

/** Articulações do corpo (lado do jogador), as mesmas que o app de iPhone usa. */
enum class Joint {
    NOSE, LEFT_EYE, RIGHT_EYE, LEFT_EAR, RIGHT_EAR, NECK,
    LEFT_SHOULDER, RIGHT_SHOULDER, LEFT_ELBOW, RIGHT_ELBOW, LEFT_WRIST, RIGHT_WRIST,
    ROOT, LEFT_HIP, RIGHT_HIP, LEFT_KNEE, RIGHT_KNEE, LEFT_ANKLE, RIGHT_ANKLE
}

/** Tipo de momento. `key` é o valor gravado em disco (igual ao do iPhone). */
enum class MomentCategory(val key: String) {
    ACAO("acao"), SAQUE("saque"), MOVIMENTO("movimento"), EXPRESSAO("expressao"), GERAL("geral");

    companion object {
        fun fromKey(k: String?): MomentCategory = entries.firstOrNull { it.key == k } ?: GERAL
    }
}

/** Parâmetros que o motor lê a cada quadro. */
data class EngineSettings(
    val armed: Boolean = false,
    val baseThreshold: Double = 0.62,
    val actionSensitivity: Double = 1.0,
    val shutter: Double = 1.0 / 1000.0,
    val burstCount: Int = 3,
    val calibrationMode: Boolean = false,
)

/** Notas de cada regra (0…1) para o painel e para a decisão. */
data class ScoreBreakdown(
    val composition: Double = 0.0,
    val completeness: Double = 0.0,
    val size: Double = 0.0,
    val face: Double = 0.0,
    val extensionScore: Double = 0.0,
    val speed: Double = 0.0,
    val serve: Double = 0.0,
    val bodyMotion: Double = 0.0,
    val blurPenalty: Double = 0.0,
    val quality: Double = 0.0,
    val moment: Double = 0.0,
    val total: Double = 0.0,
    val threshold: Double = 0.62,
    val category: MomentCategory = MomentCategory.GERAL,
    val hasSubject: Boolean = false,
)

/**
 * Uma observação de um quadro. As articulações vêm normalizadas com origem
 * embaixo à esquerda (como no Vision do iPhone), na imagem já em pé.
 */
data class FrameObservation(
    val time: Double,
    val joints: Map<Joint, Pt>,
    val bodyBox: Box?,
    val faceQuality: Float?,
    val imageWidth: Double,
    val imageHeight: Double,
)

data class EngineDecision(
    val fire: Boolean,
    val burst: Int,
    val breakdown: ScoreBreakdown,
    /** Caixa do corpo (com folga para cabeça e pés), origem em cima à esquerda. */
    val bboxTopLeft: Box?,
    /** Ponto de foco sugerido, origem em cima à esquerda. */
    val focusPoint: Pt?,
    /** Início de um golpe (para o clipe de vídeo). */
    val strokeEvent: Boolean = false,
)

fun clamp01(v: Double): Double = min(1.0, max(0.0, v))

fun dist(a: Pt, b: Pt): Double {
    val dx = a.x - b.x
    val dy = a.y - b.y
    return sqrt(dx * dx + dy * dy)
}
