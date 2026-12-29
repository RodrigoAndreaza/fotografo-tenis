package com.rodrigoandreaza.smashot.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class PoseSelectorTest {
    private fun person(cx: Double, conf: Float = 0.9f): Map<Joint, Detected> = mapOf(
        Joint.NOSE to Pt(cx, 0.8), Joint.LEFT_SHOULDER to Pt(cx + 0.05, 0.7), Joint.RIGHT_SHOULDER to Pt(cx - 0.05, 0.7),
        Joint.LEFT_ELBOW to Pt(cx + 0.07, 0.58), Joint.RIGHT_ELBOW to Pt(cx - 0.07, 0.58),
        Joint.LEFT_WRIST to Pt(cx + 0.08, 0.45), Joint.RIGHT_WRIST to Pt(cx - 0.08, 0.45),
        Joint.LEFT_HIP to Pt(cx + 0.04, 0.45), Joint.RIGHT_HIP to Pt(cx - 0.04, 0.45),
        Joint.LEFT_KNEE to Pt(cx + 0.04, 0.3), Joint.RIGHT_KNEE to Pt(cx - 0.04, 0.3),
        Joint.LEFT_ANKLE to Pt(cx + 0.04, 0.15), Joint.RIGHT_ANKLE to Pt(cx - 0.04, 0.15),
    ).mapValues { Detected(it.value, conf) }

    @Test
    fun needsThreeStableFrames() {
        val s = PoseSelector()
        assertTrue(s.select(listOf(person(0.4)), 4.0 / 3.0).joints.isEmpty())
        assertTrue(s.select(listOf(person(0.41)), 4.0 / 3.0).joints.isEmpty())
        assertEquals(13, s.select(listOf(person(0.42)), 4.0 / 3.0).joints.size)
    }

    @Test
    fun rejectsLowConfidenceGhost() {
        val s = PoseSelector()
        repeat(5) { assertTrue(s.select(listOf(person(0.4, 0.35f)), 4.0 / 3.0).joints.isEmpty()) }
    }

    @Test
    fun jumpResetsStability() {
        val s = PoseSelector()
        repeat(3) { s.select(listOf(person(0.3)), 4.0 / 3.0) }
        assertTrue(s.select(listOf(person(0.8)), 4.0 / 3.0).joints.isEmpty())
    }
}
