package com.rodrigoandreaza.smashot.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class CurationTest {
    private fun rec(id: String, burst: String, score: Double, sharp: Double, t: Long, cat: MomentCategory = MomentCategory.ACAO, fav: Boolean = false) =
        PhotoRecord(id, burst, "$id.jpg", score, cat, null, t, sharp, false, "s1", fav)

    @Test
    fun keepsSharpestOfBurst() {
        val list = listOf(rec("a", "b1", 0.8, 100.0, 0), rec("b", "b1", 0.8, 300.0, 70), rec("c", "b1", 0.8, 200.0, 140))
        assertEquals(setOf("a", "c"), Curation.toDelete(list, "s1", 30, 10))
        assertEquals(listOf(false, true, false), Curation.markBestOfBurst(list).map { it.isBestOfBurst })
    }

    @Test
    fun dropsBlurryAndKeepsFavorites() {
        val list = (0 until 8).map { rec("p$it", "b$it", 0.7, 200.0, it * 10_000L) } +
            rec("blur", "bx", 0.9, 50.0, 200_000) + rec("favblur", "by", 0.9, 50.0, 300_000, fav = true)
        val del = Curation.toDelete(list, "s1", 30, 10)
        assertTrue("blur" in del)
        assertTrue("favblur" !in del)
    }

    @Test
    fun limitPrefersVariety() {
        val list = (0 until 5).map { rec("a$it", "a$it", 0.9, 200.0, it * 500L) } +
            rec("serve", "s", 0.8, 200.0, 100_000, MomentCategory.SAQUE)
        val keep = Curation.selectDiverse(list, 2)
        assertTrue("serve" in keep)
    }

    @Test
    fun cropStaysInsideImage() {
        val c = Curation.suggestedCrop(Box(0.9, 0.1, 0.1, 0.85), 4032.0, 3024.0)
        assertTrue(c.minX >= 0 && c.maxX <= 4032.0 + 1e-6 && c.minY >= 0 && c.maxY <= 3024.0 + 1e-6)
        assertEquals(0.8, c.width / c.height, 1e-6)
    }

    @Test
    fun laplacianSeesEdges() {
        val w = 20; val h = 20
        val flat = IntArray(w * h) { 128 }
        val edges = IntArray(w * h) { if ((it % w) % 2 == 0) 0 else 255 }
        assertEquals(0.0, Curation.laplacianVariance(flat, w, h), 1e-9)
        assertTrue(Curation.laplacianVariance(edges, w, h) > 1000)
    }
}
