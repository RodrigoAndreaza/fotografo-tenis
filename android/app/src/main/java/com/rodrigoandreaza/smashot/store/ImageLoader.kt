package com.rodrigoandreaza.smashot.store

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Matrix
import android.graphics.Rect
import android.util.LruCache
import androidx.exifinterface.media.ExifInterface
import java.io.File
import kotlin.math.max

/** Carrega fotos já "em pé" (orientação EXIF aplicada), reduzidas para a tela. */
object ImageLoader {
    private val cache = object : LruCache<String, Bitmap>(48 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap) = value.byteCount
    }

    fun rotationOf(file: File): Int =
        runCatching { ExifInterface(file).rotationDegrees }.getOrDefault(0)

    /** Tamanho da foto em pé (largura, altura) em pixels. */
    fun uprightSize(file: File): Pair<Int, Int>? {
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, o)
        if (o.outWidth <= 0) return null
        val r = rotationOf(file)
        return if (r == 90 || r == 270) o.outHeight to o.outWidth else o.outWidth to o.outHeight
    }

    fun load(file: File, maxPixel: Int, useCache: Boolean = maxPixel <= 1600): Bitmap? {
        val key = "${file.path}-$maxPixel"
        if (useCache) cache.get(key)?.let { return it }
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, o)
        if (o.outWidth <= 0) return null
        var sample = 1
        while (max(o.outWidth, o.outHeight) / (sample * 2) >= maxPixel) sample *= 2
        val raw = BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
        val scale = maxPixel.toFloat() / max(raw.width, raw.height)
        val out = transform(raw, rotationOf(file), if (scale < 1f) scale else 1f)
        if (useCache) cache.put(key, out)
        return out
    }

    private fun transform(src: Bitmap, rotation: Int, scale: Float): Bitmap {
        if (rotation == 0 && scale == 1f) return src
        val m = Matrix().apply { postScale(scale, scale); postRotate(rotation.toFloat()) }
        val out = Bitmap.createBitmap(src, 0, 0, src.width, src.height, m, true)
        if (out !== src) src.recycle()
        return out
    }

    /**
     * Recorta em resolução total a região pedida (pixels da foto em pé), lendo do arquivo
     * só o pedaço necessário.
     */
    fun cropUpright(file: File, x: Int, y: Int, w: Int, h: Int): Bitmap? {
        val rot = rotationOf(file)
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, o)
        val rw = o.outWidth
        val rh = o.outHeight
        if (rw <= 0) return null
        // Retângulo em pé → retângulo no arquivo (antes da rotação).
        val r = when (rot) {
            90 -> Rect(y, rh - x - w, y + h, rh - x)
            180 -> Rect(rw - x - w, rh - y - h, rw - x, rh - y)
            270 -> Rect(rw - y - h, x, rw - y, x + w)
            else -> Rect(x, y, x + w, y + h)
        }
        if (!r.intersect(0, 0, rw, rh)) return null
        val decoder = runCatching {
            @Suppress("DEPRECATION")
            BitmapRegionDecoder.newInstance(file.path, false)
        }.getOrNull() ?: return null
        val part = try { decoder.decodeRegion(r, null) } finally { decoder.recycle() } ?: return null
        return transform(part, rot, 1f)
    }

    fun evict(file: File) {
        val prefix = file.path + "-"
        cache.snapshot().keys.filter { it.startsWith(prefix) }.forEach { cache.remove(it) }
    }

}
