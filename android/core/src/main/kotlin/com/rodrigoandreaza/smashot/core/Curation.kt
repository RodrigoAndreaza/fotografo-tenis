package com.rodrigoandreaza.smashot.core

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** Uma foto (ou clipe) guardada no app. `bbox` com origem em cima à esquerda, normalizada. */
data class PhotoRecord(
    val id: String,
    val burstId: String,
    val fileName: String,
    val score: Double,
    val category: MomentCategory,
    val bbox: Box?,
    /** Momento do disparo, em milissegundos. */
    val date: Long,
    val sharpness: Double? = null,
    val isBestOfBurst: Boolean = false,
    val sessionId: String? = null,
    val favorite: Boolean = false,
    val pixelWidth: Int? = null,
    val pixelHeight: Int? = null,
    val videoFile: String? = null,
    val duration: Double? = null,
) {
    val isVideo get() = videoFile != null
}

/**
 * Curadoria automática, igual à do iPhone: melhor foto de cada rajada, descarte das
 * tremidas e limite de N melhores por sessão, variando os momentos.
 * Fotos com estrela nunca são apagadas.
 */
object Curation {

    fun medianSharpness(list: List<PhotoRecord>): Double {
        val s = list.mapNotNull { it.sharpness }.sorted()
        return if (s.isEmpty()) 1.0 else max(s[s.size / 2], 1e-6)
    }

    fun finalScore(r: PhotoRecord, median: Double): Double {
        val f = r.sharpness?.let { min(1.15, max(0.6, sqrt(it / median))) } ?: 1.0
        return r.score * f
    }

    /** Marca a foto mais nítida de cada rajada. */
    fun markBestOfBurst(records: List<PhotoRecord>): List<PhotoRecord> {
        val best = records.groupBy { it.burstId }
            .mapValues { (_, g) -> g.maxByOrNull { it.sharpness ?: 0.0 }?.id }
        return records.map { it.copy(isBestOfBurst = best[it.burstId] == it.id) }
    }

    /** Ordena pela nota do fotógrafo ajustada pela nitidez relativa. */
    fun ranked(records: List<PhotoRecord>, includeAll: Boolean): List<PhotoRecord> {
        val median = medianSharpness(records)
        val list = if (includeAll) records else records.filter { it.isBestOfBurst || it.favorite }
        return list.sortedByDescending { finalScore(it, median) }
    }

    /** Ids que a curadoria apaga nesta sessão. */
    fun toDelete(records: List<PhotoRecord>, sessionId: String, keepCount: Int, clipKeepCount: Int): Set<String> {
        val out = HashSet<String>()
        val photos = records.filter { it.sessionId == sessionId && !it.isVideo }
        val clips = records.filter { it.sessionId == sessionId && it.isVideo }

        // 0. Vídeos: os N melhores clipes, variando os tipos de golpe.
        if (clips.size > clipKeepCount) {
            val keep = selectDiverse(clips, clipKeepCount)
            clips.filter { it.id !in keep && !it.favorite }.forEach { out += it.id }
        }

        // 1. Rajadas: fica só a mais nítida.
        for ((_, g) in photos.groupBy { it.burstId }) {
            if (g.size <= 1) continue
            val best = g.maxByOrNull { it.sharpness ?: 0.0 } ?: continue
            g.filter { it.id != best.id && !it.favorite }.forEach { out += it.id }
        }

        // 2. Tremidas: bem menos nítidas que o normal da sessão.
        var remaining = photos.filter { it.id !in out }
        val sharps = remaining.mapNotNull { it.sharpness }.sorted()
        if (sharps.size >= 6) {
            val median = sharps[sharps.size / 2]
            for (r in remaining) {
                val s = r.sharpness
                if (!r.favorite && s != null && s < 0.45 * median) out += r.id
            }
        }

        // 3. Limite: as N melhores, com variedade de momentos.
        remaining = remaining.filter { it.id !in out }
        if (remaining.size > keepCount) {
            val keep = selectDiverse(remaining, keepCount)
            remaining.filter { it.id !in keep && !it.favorite }.forEach { out += it.id }
        }
        return out
    }

    /** Seleção gulosa: maior nota, penalizando tipo repetido e fotos quase iguais (mesmo tipo, < 4 s). */
    fun selectDiverse(list: List<PhotoRecord>, count: Int): Set<String> {
        val median = medianSharpness(list)
        val kept = list.filter { it.favorite }.toMutableList()
        val pool = list.filter { !it.favorite }.toMutableList()
        val catCount = HashMap<MomentCategory, Int>()
        for (r in kept) catCount[r.category] = (catCount[r.category] ?: 0) + 1
        while (kept.size < count && pool.isNotEmpty()) {
            var bestIdx = 0
            var bestVal = Double.NEGATIVE_INFINITY
            for ((i, r) in pool.withIndex()) {
                var v = finalScore(r, median) - 0.04 * (catCount[r.category] ?: 0)
                if (kept.any { it.category == r.category && abs(it.date - r.date) < 4000 }) v -= 0.1
                if (v > bestVal) { bestVal = v; bestIdx = i }
            }
            val r = pool.removeAt(bestIdx)
            kept += r
            catCount[r.category] = (catCount[r.category] ?: 0) + 1
        }
        return kept.map { it.id }.toSet()
    }

    /** Recorte sugerido (em pixels da imagem em pé) centrado no jogador, na proporção pedida. */
    fun suggestedCrop(bbox: Box?, w: Double, h: Double, aspect: Double = 4.0 / 5.0): Box {
        val b = bbox ?: Box(0.3, 0.1, 0.4, 0.8)
        val bx = b.minX * w
        val by = b.minY * h
        val bw = b.width * w
        val bh = b.height * h
        var ch = min(h, bh * 1.3)
        var cw = ch * aspect
        if (cw > w) { cw = w; ch = min(h, cw / aspect) }
        if (cw < bw * 1.1) { cw = min(w, bw * 1.1); ch = min(h, cw / aspect) }
        var x = bx + bw / 2 - cw / 2
        var y = by - (ch - bh) * 0.45
        x = min(max(0.0, x), w - cw)
        y = min(max(0.0, y), h - ch)
        return Box(x, y, cw, ch)
    }

    /** Nitidez: variância do Laplaciano sobre a imagem em tons de cinza (0…255). */
    fun laplacianVariance(gray: IntArray, w: Int, h: Int): Double {
        if (w <= 2 || h <= 2) return 0.0
        var sum = 0.0
        var sumSq = 0.0
        var n = 0.0
        for (y in 1 until h - 1) {
            val row = y * w
            for (x in 1 until w - 1) {
                val i = row + x
                val v = (4 * gray[i] - gray[i - 1] - gray[i + 1] - gray[i - w] - gray[i + w]).toDouble()
                sum += v
                sumSq += v * v
                n += 1
            }
        }
        if (n == 0.0) return 0.0
        val mean = sum / n
        return sumSq / n - mean * mean
    }
}
