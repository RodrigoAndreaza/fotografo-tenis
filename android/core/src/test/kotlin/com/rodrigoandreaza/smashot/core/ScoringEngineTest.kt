package com.rodrigoandreaza.smashot.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class ScoringEngineTest {

    /** Jogador em pé, de frente, corpo inteiro no terço esquerdo (origem embaixo). */
    private fun standing(cx: Double = 1.0 / 3.0, wristY: Double = 0.45, wristDx: Double = 0.08): Map<Joint, Pt> = mapOf(
        Joint.NOSE to Pt(cx, 0.80),
        Joint.NECK to Pt(cx, 0.72),
        Joint.LEFT_SHOULDER to Pt(cx + 0.05, 0.72),
        Joint.RIGHT_SHOULDER to Pt(cx - 0.05, 0.72),
        Joint.LEFT_ELBOW to Pt(cx + 0.07, 0.58),
        Joint.RIGHT_ELBOW to Pt(cx - 0.07, 0.58),
        Joint.LEFT_WRIST to Pt(cx + wristDx, wristY),
        Joint.RIGHT_WRIST to Pt(cx - 0.08, 0.45),
        Joint.ROOT to Pt(cx, 0.45),
        Joint.LEFT_HIP to Pt(cx + 0.04, 0.45),
        Joint.RIGHT_HIP to Pt(cx - 0.04, 0.45),
        Joint.LEFT_KNEE to Pt(cx + 0.04, 0.30),
        Joint.RIGHT_KNEE to Pt(cx - 0.04, 0.30),
        Joint.LEFT_ANKLE to Pt(cx + 0.04, 0.15),
        Joint.RIGHT_ANKLE to Pt(cx - 0.04, 0.15),
    )

    private fun obs(t: Double, j: Map<Joint, Pt>, face: Float? = 0.5f) =
        FrameObservation(t, j, Box.around(j.values), face, 1440.0, 1080.0)

    @Test
    fun noSubjectNeverFires() {
        val e = ScoringEngine()
        e.settings = EngineSettings(armed = true)
        val d = e.process(FrameObservation(0.0, emptyMap(), null, null, 1440.0, 1080.0))
        assertFalse(d.fire)
        assertFalse(d.breakdown.hasSubject)
    }

    @Test
    fun calmPlayerGetsScoredAndCategorized() {
        val e = ScoringEngine()
        e.settings = EngineSettings(armed = false)
        val d = e.process(obs(0.0, standing()))
        assertTrue(d.breakdown.hasSubject)
        assertTrue(d.breakdown.completeness > 0.9, "corpo inteiro: ${d.breakdown.completeness}")
        assertTrue(d.breakdown.composition > 0.6, "terços: ${d.breakdown.composition}")
        assertEquals(MomentCategory.EXPRESSAO, d.breakdown.category)
        val tl = d.bboxTopLeft!!
        assertTrue(tl.minY >= 0 && tl.maxY <= 1)
    }

    @Test
    fun fastSwingFiresBurstWhenArmed() {
        val e = ScoringEngine()
        e.settings = EngineSettings(armed = true, burstCount = 3)
        var fired: EngineDecision? = null
        // Punho esquerdo acelera em arco largo (golpe), 30 quadros/s.
        for (i in 0 until 30) {
            val t = i / 30.0
            val phase = if (i < 10) 0.0 else (i - 10) * 0.3
            val wx = 0.08 + 0.25 * kotlin.math.sin(phase)
            val wy = 0.45 + 0.20 * kotlin.math.sin(phase * 0.5)
            val d = e.process(obs(t, standing(wristY = wy, wristDx = wx)))
            if (d.fire && fired == null) fired = d
        }
        val f = fired
        assertTrue(f != null, "deveria disparar no golpe")
        assertEquals(MomentCategory.ACAO, f.breakdown.category)
        assertEquals(3, f.burst)
    }

    @Test
    fun disarmedNeverFires() {
        val e = ScoringEngine()
        e.settings = EngineSettings(armed = false)
        for (i in 0 until 30) {
            val phase = if (i < 10) 0.0 else (i - 10) * 0.3
            val d = e.process(obs(i / 30.0, standing(wristDx = 0.08 + 0.25 * kotlin.math.sin(phase))))
            assertFalse(d.fire)
        }
    }
}
