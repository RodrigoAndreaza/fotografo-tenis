package com.rodrigoandreaza.smashot.ui

import android.graphics.Bitmap
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rodrigoandreaza.smashot.R
import com.rodrigoandreaza.smashot.core.Box as NBox
import com.rodrigoandreaza.smashot.core.Curation
import com.rodrigoandreaza.smashot.core.PhotoRecord
import com.rodrigoandreaza.smashot.store.ImageLoader
import com.rodrigoandreaza.smashot.store.PhotoStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Locale
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

private const val ASPECT = 4f / 5f

private class Loaded(val bmp: Bitmap, val fullW: Int, val fullH: Int)

/** Recorte 4:5: a moldura fica parada e a foto se move por baixo dela. */
@Composable
fun CropScreen(store: PhotoStore, record: PhotoRecord, onBack: () -> Unit) {
    val file = store.fileFor(record)
    val loaded by produceState<Loaded?>(null, record.id) {
        value = withContext(Dispatchers.IO) {
            val size = ImageLoader.uprightSize(file) ?: return@withContext null
            val bmp = ImageLoader.load(file, 2048, useCache = false) ?: return@withContext null
            Loaded(bmp, size.first, size.second)
        }
    }
    // Estado: zoom (px da tela por px da foto) e centro do recorte (px da foto em pé).
    var zoom by remember { mutableStateOf(0f) }
    var center by remember { mutableStateOf(Offset.Zero) }
    var frame by remember { mutableStateOf(Rect.Zero) }
    var message by remember { mutableStateOf<String?>(null) }
    var saving by remember { mutableStateOf(false) }

    fun suggestion(l: Loaded, f: Rect) {
        val s = Curation.suggestedCrop(record.bbox, l.fullW.toDouble(), l.fullH.toDouble())
        zoom = f.width / s.width.toFloat()
        center = Offset((s.minX + s.width / 2).toFloat(), (s.minY + s.height / 2).toFloat())
    }

    fun clamp(l: Loaded) {
        if (frame.width <= 0f) return
        val minZoom = max(frame.width / l.fullW, frame.height / l.fullH)
        zoom = zoom.coerceIn(minZoom, minZoom * 12)
        val hw = frame.width / zoom / 2
        val hh = frame.height / zoom / 2
        center = Offset(center.x.coerceIn(hw, l.fullW - hw), center.y.coerceIn(hh, l.fullH - hh))
    }

    fun cropRect(): NBox {
        val w = frame.width / zoom
        val h = frame.height / zoom
        return NBox((center.x - w / 2).toDouble(), (center.y - h / 2).toDouble(), w.toDouble(), h.toDouble())
    }

    LaunchedEffect(loaded, frame) {
        val l = loaded
        if (l != null && frame.width > 0f) {
            if (zoom == 0f) suggestion(l, frame)
            clamp(l)
        }
    }

    val savedText = stringResource(R.string.crop_saved)
    val failText = stringResource(R.string.save_failed)

    Surface(Modifier.fillMaxSize(), color = Color.Black) {
        BoxWithConstraints(Modifier.fillMaxSize().safeDrawingPadding()) {
            val landscape = maxWidth > maxHeight
            val editor: @Composable (Modifier) -> Unit = { mod ->
                Box(
                    mod.onSizeChanged { sz ->
                        val pad = 24f
                        val aw = sz.width - 2 * pad
                        val ah = sz.height - 2 * pad
                        val fw = min(aw, ah * ASPECT)
                        val fh = fw / ASPECT
                        val f = Rect(Offset((sz.width - fw) / 2, (sz.height - fh) / 2), Size(fw, fh))
                        frame = f
                    },
                    contentAlignment = Alignment.Center,
                ) {
                    val l = loaded
                    if (l == null) {
                        CircularProgressIndicator(color = Color.White)
                    } else {
                        Canvas(
                            Modifier
                                .fillMaxSize()
                                .pointerInput(l) {
                                    detectTransformGestures { _, pan, z, _ ->
                                        zoom *= z
                                        center -= pan / zoom
                                        clamp(l)
                                    }
                                }
                        ) {
                            if (zoom <= 0f) return@Canvas
                            val k = l.bmp.width.toFloat() / l.fullW   // px do bitmap por px da foto
                            val topLeft = frame.center - center * zoom
                            drawImage(
                                l.bmp.asImageBitmap(),
                                srcOffset = IntOffset.Zero,
                                srcSize = IntSize(l.bmp.width, l.bmp.height),
                                dstOffset = IntOffset(topLeft.x.roundToInt(), topLeft.y.roundToInt()),
                                dstSize = IntSize((l.bmp.width / k * zoom).roundToInt(), (l.bmp.height / k * zoom).roundToInt()),
                            )
                            val dim = Color.Black.copy(alpha = 0.55f)
                            drawRect(dim, Offset.Zero, Size(size.width, frame.top))
                            drawRect(dim, Offset(0f, frame.bottom), Size(size.width, size.height - frame.bottom))
                            drawRect(dim, Offset(0f, frame.top), Size(frame.left, frame.height))
                            drawRect(dim, Offset(frame.right, frame.top), Size(size.width - frame.right, frame.height))
                            drawRect(Color.White, frame.topLeft, frame.size, style = Stroke(2.dp.toPx()))
                        }
                    }
                }
            }
            val panel: @Composable (Modifier) -> Unit = { mod ->
                Column(
                    mod.verticalScroll(rememberScrollState()).padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Text(stringResource(R.string.crop_title), color = Color.White, style = MaterialTheme.typography.titleMedium)
                    Text(stringResource(R.string.crop_hint), color = Color.Gray, fontSize = 12.sp)
                    val l = loaded
                    if (l != null && zoom > 0f && frame.width > 0f) {
                        val c = cropRect()
                        val w = c.width.roundToInt()
                        val h = c.height.roundToInt()
                        Text(
                            stringResource(R.string.crop_output, w, h, String.format(Locale.getDefault(), "%.1f", w * h / 1_000_000.0)),
                            color = if (w >= 1080) Color(0xFF66BB6A) else Color(0xFFFFA726), fontSize = 12.sp, fontWeight = FontWeight.Bold,
                        )
                        if (w < 1080) Text(stringResource(R.string.crop_low), color = Color(0xFFFFA726), fontSize = 11.sp)
                        Text(stringResource(R.string.crop_original, l.fullW, l.fullH), color = Color.Gray, fontSize = 11.sp)
                    }
                    message?.let { Text(it, color = Color(0xFF66BB6A), fontWeight = FontWeight.Bold, fontSize = 12.sp) }
                    Button(
                        onClick = {
                            saving = true
                            store.exportToGallery(record, cropRect()) { ok -> saving = false; message = if (ok) savedText else failText }
                        },
                        enabled = loaded != null && !saving,
                        modifier = Modifier.fillMaxWidth(),
                    ) { Text(stringResource(R.string.save_crop)) }
                    OutlinedButton(
                        onClick = { loaded?.let { suggestion(it, frame); clamp(it) } },
                        modifier = Modifier.fillMaxWidth(),
                    ) { Text(stringResource(R.string.back_to_suggestion), color = Color.White) }
                    OutlinedButton(onClick = onBack, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.back), color = Color.White) }
                }
            }
            if (landscape) {
                Row(Modifier.fillMaxSize()) {
                    editor(Modifier.weight(1f).fillMaxHeight())
                    panel(Modifier.width(280.dp).fillMaxHeight())
                }
            } else {
                Column(Modifier.fillMaxSize()) {
                    editor(Modifier.weight(1f).fillMaxWidth())
                    panel(Modifier.fillMaxWidth())
                }
            }
        }
    }
}
