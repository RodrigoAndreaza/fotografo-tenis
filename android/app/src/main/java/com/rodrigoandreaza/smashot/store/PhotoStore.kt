package com.rodrigoandreaza.smashot.store

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.FileProvider
import com.rodrigoandreaza.smashot.Prefs
import com.rodrigoandreaza.smashot.core.Box
import com.rodrigoandreaza.smashot.core.Curation
import com.rodrigoandreaza.smashot.core.MomentCategory
import com.rodrigoandreaza.smashot.core.PhotoRecord
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/** Contexto anexado a cada disparo. */
data class PhotoContext(
    val id: String,
    val burstId: String,
    val score: Double,
    val category: MomentCategory,
    val bbox: Box?,
    val date: Long,
)

/**
 * Guarda as fotos no app, mede a nitidez e faz a curadoria automática
 * (a mesma regra do iPhone, em core/Curation). Fotos com estrela nunca são apagadas.
 */
class PhotoStore(private val context: Context, private val prefs: Prefs) {
    val folder = File(context.filesDir, "Fotos").apply { mkdirs() }
    private val indexFile = File(folder, "index.json")
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    var records by mutableStateOf<List<PhotoRecord>>(emptyList())
        private set
    var discardedThisSession by mutableIntStateOf(0)
        private set
    var keepCount by mutableIntStateOf(prefs.keepCount)
        private set
    var autoClean by mutableStateOf(prefs.autoClean)
        private set
    var currentSessionId: String? = null
        private set
    private var curateTask: Runnable? = null

    init {
        records = Curation.markBestOfBurst(load())
    }

    val keptThisSession: Int
        get() = currentSessionId?.let { s -> records.count { it.sessionId == s && !it.isVideo } } ?: 0

    fun setKeep(v: Int) { keepCount = v; prefs.keepCount = v; scheduleCurate(300) }
    fun changeAutoClean(v: Boolean) { autoClean = v; prefs.autoClean = v; scheduleCurate(300) }

    fun fileFor(r: PhotoRecord) = File(folder, r.fileName)
    fun newPhotoFile(id: String) = File(folder, "$id.jpg")

    // MARK: Sessão

    fun beginSession() {
        currentSessionId = UUID.randomUUID().toString()
        discardedThisSession = 0
    }

    fun endSession() = scheduleCurate(2000)

    fun addPhoto(file: File, ctx: PhotoContext) {
        val session = currentSessionId
        io.execute {
            val size = ImageLoader.uprightSize(file)
            val sharp = sharpness(file, ctx.bbox)
            val rec = PhotoRecord(
                id = ctx.id, burstId = ctx.burstId, fileName = file.name, score = ctx.score,
                category = ctx.category, bbox = ctx.bbox, date = ctx.date, sharpness = sharp,
                sessionId = session, pixelWidth = size?.first, pixelHeight = size?.second,
            )
            main.post {
                records = Curation.markBestOfBurst(records + rec)
                persist()
                scheduleCurate(2000)
            }
        }
    }

    fun toggleFavorite(id: String) {
        records = records.map { if (it.id == id) it.copy(favorite = !it.favorite) else it }
        persist()
    }

    fun isFavorite(id: String) = records.firstOrNull { it.id == id }?.favorite ?: false

    fun ranked(includeAll: Boolean) = Curation.ranked(records, includeAll)

    // MARK: Curadoria

    /** Agrupa várias chegadas de foto numa só curadoria. */
    private fun scheduleCurate(delayMs: Long) {
        if (curateTask != null && delayMs > 1000) return
        curateTask?.let { main.removeCallbacks(it) }
        val t = Runnable { curateTask = null; curate() }
        curateTask = t
        main.postDelayed(t, delayMs)
    }

    private fun curate() {
        if (!autoClean) return
        val session = currentSessionId ?: records.lastOrNull()?.sessionId ?: return
        val del = Curation.toDelete(records, session, keepCount, clipKeepCount = 10)
        if (del.isNotEmpty()) delete(del, countAsDiscarded = true)
        records = Curation.markBestOfBurst(records)
    }

    fun deleteSelected(ids: Set<String>) = delete(ids, countAsDiscarded = false)

    fun deleteAll() = delete(records.filter { !it.favorite }.map { it.id }.toSet(), countAsDiscarded = false)

    private fun delete(ids: Set<String>, countAsDiscarded: Boolean) {
        val victims = records.filter { it.id in ids }
        records = records.filter { it.id !in ids }
        if (countAsDiscarded) discardedThisSession += victims.size
        persist()
        val files = victims.map { fileFor(it) }
        io.execute { files.forEach { ImageLoader.evict(it); it.delete() } }
    }

    // MARK: Nitidez

    private fun sharpness(file: File, region: Box?): Double {
        val bmp = ImageLoader.load(file, 900, useCache = false) ?: return 0.0
        var x0 = 0; var y0 = 0; var w = bmp.width; var h = bmp.height
        if (region != null && region.width > 0.02 && region.height > 0.02) {
            x0 = (region.minX * bmp.width).toInt().coerceIn(0, bmp.width - 1)
            y0 = (region.minY * bmp.height).toInt().coerceIn(0, bmp.height - 1)
            w = (region.width * bmp.width).toInt().coerceAtMost(bmp.width - x0)
            h = (region.height * bmp.height).toInt().coerceAtMost(bmp.height - y0)
        }
        if (w <= 2 || h <= 2) return 0.0
        val px = IntArray(w * h)
        bmp.getPixels(px, 0, w, x0, y0, w, h)
        bmp.recycle()
        for (i in px.indices) {
            val c = px[i]
            px[i] = (((c shr 16) and 0xFF) * 299 + ((c shr 8) and 0xFF) * 587 + (c and 0xFF) * 114) / 1000
        }
        return Curation.laplacianVariance(px, w, h)
    }

    // MARK: Disco

    private fun persist() {
        val snapshot = records
        io.execute {
            val arr = JSONArray()
            for (r in snapshot) arr.put(toJson(r))
            val tmp = File(folder, "index.json.tmp")
            tmp.writeText(arr.toString())
            tmp.renameTo(indexFile)
        }
    }

    private fun load(): List<PhotoRecord> = runCatching {
        val arr = JSONArray(indexFile.readText())
        (0 until arr.length()).mapNotNull { i -> fromJson(arr.getJSONObject(i)) }
            .filter { File(folder, it.fileName).exists() }
    }.getOrDefault(emptyList())

    private fun toJson(r: PhotoRecord) = JSONObject().apply {
        put("id", r.id); put("burstID", r.burstId); put("fileName", r.fileName)
        put("score", r.score); put("category", r.category.key); put("date", r.date)
        r.bbox?.let { put("bbox", JSONArray(listOf(it.minX, it.minY, it.width, it.height))) }
        r.sharpness?.let { put("sharpness", it) }
        r.sessionId?.let { put("sessionID", it) }
        put("favorite", r.favorite)
        r.pixelWidth?.let { put("pixelWidth", it) }
        r.pixelHeight?.let { put("pixelHeight", it) }
    }

    private fun fromJson(o: JSONObject): PhotoRecord? = runCatching {
        val b = o.optJSONArray("bbox")
        PhotoRecord(
            id = o.getString("id"), burstId = o.getString("burstID"), fileName = o.getString("fileName"),
            score = o.getDouble("score"), category = MomentCategory.fromKey(o.optString("category")),
            bbox = b?.let { Box(it.getDouble(0), it.getDouble(1), it.getDouble(2), it.getDouble(3)) },
            date = o.getLong("date"),
            sharpness = if (o.has("sharpness")) o.getDouble("sharpness") else null,
            sessionId = if (o.has("sessionID")) o.getString("sessionID") else null,
            favorite = o.optBoolean("favorite", false),
            pixelWidth = if (o.has("pixelWidth")) o.getInt("pixelWidth") else null,
            pixelHeight = if (o.has("pixelHeight")) o.getInt("pixelHeight") else null,
        )
    }.getOrNull()

    // MARK: Galeria do aparelho e compartilhar

    /** Salva na galeria (Imagens/Smashot). `crop` em pixels da foto em pé; nulo = original. */
    fun exportToGallery(r: PhotoRecord, crop: Box?, done: (Boolean) -> Unit) {
        io.execute {
            val ok = runCatching {
                val file = fileFor(r)
                if (crop == null) {
                    writeToGallery("Smashot_${r.id.take(8)}.jpg") { out -> file.inputStream().use { it.copyTo(out) } }
                } else {
                    val bmp = ImageLoader.cropUpright(
                        file, crop.minX.toInt(), crop.minY.toInt(), crop.width.toInt(), crop.height.toInt(),
                    ) ?: error("recorte")
                    writeToGallery("Smashot_${r.id.take(8)}_4x5.jpg") { out ->
                        bmp.compress(Bitmap.CompressFormat.JPEG, 95, out)
                    }
                    bmp.recycle()
                }
            }.isSuccess
            main.post { done(ok) }
        }
    }

    private fun writeToGallery(name: String, write: (java.io.OutputStream) -> Unit) {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
            put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Smashot")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: error("galeria")
        try {
            resolver.openOutputStream(uri)?.use(write) ?: error("galeria")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }

    fun shareIntent(r: PhotoRecord): Intent {
        val uri: Uri = FileProvider.getUriForFile(context, context.packageName + ".files", fileFor(r))
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "image/jpeg"
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return Intent.createChooser(send, null)
    }
}
