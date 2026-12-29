package com.rodrigoandreaza.smashot.core

import kotlin.math.hypot
import kotlin.math.max

/** Uma articulação detectada com a confiança do detector (0…1). */
data class Detected(val point: Pt, val confidence: Float)

/**
 * Escolhe a pessoa do quadro e descarta detecções implausíveis (texturas, reflexos,
 * padrões de tela) que geravam "esqueletos fantasmas". Só aceita quem aparece em
 * quadros seguidos no mesmo lugar. Mesma regra do FrameAnalyzer do iPhone.
 */
class PoseSelector(
    private val minConfidence: Float = 0.3f,
    private val minMeanConfidence: Float = 0.45f,
) {
    private var stableCount = 0
    private var lastCenter: Pt? = null

    data class Result(val joints: Map<Joint, Pt>, val box: Box?)

    /**
     * @param candidates pessoas detectadas, com pontos normalizados (origem embaixo à esquerda)
     * @param aspect largura / altura da imagem em pé
     */
    fun select(candidates: List<Map<Joint, Detected>>, aspect: Double): Result {
        var bestJoints: Map<Joint, Pt> = emptyMap()
        var bestBox: Box? = null
        var bestArea = 0.0
        for (c in candidates) {
            val joints = HashMap<Joint, Pt>()
            var confSum = 0f
            for ((j, d) in c) {
                if (d.confidence > minConfidence &&
                    d.point.x in 0.0..1.0 && d.point.y in 0.0..1.0
                ) {
                    joints[j] = d.point
                    confSum += d.confidence
                }
            }
            if (joints.size < 8) continue
            if (confSum / joints.size < minMeanConfidence) continue
            val hasShoulder = Joint.LEFT_SHOULDER in joints || Joint.RIGHT_SHOULDER in joints
            val hasHip = Joint.LEFT_HIP in joints || Joint.RIGHT_HIP in joints
            if (!hasShoulder || !hasHip) continue
            val box = Box.around(joints.values)
            if (box.height <= 0.06) continue
            val ratio = box.height / max(box.width * aspect, 0.001)
            if (ratio <= 0.6 || ratio >= 8) continue
            val area = box.width * box.height
            if (area > bestArea) {
                bestArea = area
                bestJoints = joints
                bestBox = box
            }
        }

        val b = bestBox
        if (b != null) {
            val c = Pt(b.midX, b.midY)
            val lc = lastCenter
            stableCount = if (lc != null && hypot(c.x - lc.x, c.y - lc.y) < 0.15) stableCount + 1 else 1
            lastCenter = c
        } else {
            stableCount = 0
            lastCenter = null
        }
        if (stableCount < 3) return Result(emptyMap(), null)
        return Result(bestJoints, bestBox)
    }

    fun reset() {
        stableCount = 0
        lastCenter = null
    }
}
