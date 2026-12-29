package com.rodrigoandreaza.smashot.ui

import android.text.format.DateFormat
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Crop
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.StarBorder
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rodrigoandreaza.smashot.R
import com.rodrigoandreaza.smashot.core.PhotoRecord
import com.rodrigoandreaza.smashot.store.ImageLoader
import com.rodrigoandreaza.smashot.store.PhotoStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Date
import java.util.Locale

/** Tela cheia: deslizar entre fotos, zoom com pinça e toque duplo. */
@Composable
fun ViewerScreen(store: PhotoStore, items: List<PhotoRecord>, startId: String, onBack: () -> Unit, onCrop: (PhotoRecord) -> Unit) {
    val context = LocalContext.current
    val start = items.indexOfFirst { it.id == startId }.coerceAtLeast(0)
    val pager = rememberPagerState(initialPage = start) { items.size }
    var chrome by remember { mutableStateOf(true) }
    var message by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(pager.currentPage) { message = null }

    Surface(Modifier.fillMaxSize(), color = Color.Black) {
        if (items.isEmpty()) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                Text(stringResource(R.string.photo_unavailable), color = Color.White)
                Button(onClick = onBack) { Text(stringResource(R.string.back)) }
            }
            return@Surface
        }
        HorizontalPager(pager, Modifier.fillMaxSize(), key = { items[it].id }) { page ->
            ZoomablePhoto(store, items[page]) { chrome = !chrome }
        }

        val r = items.getOrNull(pager.currentPage) ?: return@Surface
        val fav = store.isFavorite(r.id)
        val savingText = stringResource(R.string.saving)
        val savedText = stringResource(R.string.original_saved)
        val failText = stringResource(R.string.save_failed)

        AnimatedVisibility(chrome, enter = fadeIn(), exit = fadeOut()) {
            Column(Modifier.fillMaxSize()) {
                Row(
                    Modifier
                        .fillMaxWidth()
                        .background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.7f), Color.Transparent)))
                        .safeDrawingPadding()
                        .padding(horizontal = 8.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.back), tint = Color.White) }
                    Column(Modifier.weight(1f)) {
                        Text(
                            stringResource(R.string.position, pager.currentPage + 1, items.size, r.category.label()),
                            color = Color.White, fontWeight = FontWeight.Bold, fontSize = 15.sp,
                        )
                        Text(
                            stringResource(R.string.score_line, (r.score * 100).toInt(), detail(context, r)),
                            color = Color.White.copy(alpha = 0.7f), fontSize = 12.sp,
                        )
                    }
                    IconButton(onClick = { store.toggleFavorite(r.id) }) {
                        Icon(if (fav) Icons.Filled.Star else Icons.Filled.StarBorder, stringResource(R.string.favorite), tint = Color.Yellow)
                    }
                    IconButton(onClick = { context.startActivity(store.shareIntent(r)) }) {
                        Icon(Icons.Filled.Share, stringResource(R.string.share), tint = Color.White)
                    }
                }
                Spacer(Modifier.weight(1f))
                Row(
                    Modifier
                        .fillMaxWidth()
                        .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.7f))))
                        .safeDrawingPadding()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    message?.let { Text(it, color = Color(0xFF66BB6A), fontSize = 12.sp, fontWeight = FontWeight.Bold) }
                    Spacer(Modifier.weight(1f))
                    OutlinedButton(onClick = {
                        message = savingText
                        store.exportToGallery(r, null) { ok -> message = if (ok) savedText else failText }
                    }) {
                        Icon(Icons.Filled.Download, null, tint = Color.White)
                        Text(" " + stringResource(R.string.save_original), color = Color.White)
                    }
                    Button(onClick = { onCrop(r) }) {
                        Icon(Icons.Filled.Crop, null)
                        Text(" " + stringResource(R.string.crop_45))
                    }
                }
            }
        }
    }
}

private fun detail(context: android.content.Context, r: PhotoRecord): String {
    val time = DateFormat.getTimeFormat(context).format(Date(r.date))
    val w = r.pixelWidth
    val h = r.pixelHeight
    if (w == null || h == null) return time
    return time + " · " + String.format(Locale.US, "%.1f MP · %d×%d", w * h / 1_000_000.0, w, h)
}

@Composable
private fun ZoomablePhoto(store: PhotoStore, r: PhotoRecord, onTap: () -> Unit) {
    val file = store.fileFor(r)
    // Primeiro uma versão leve, depois a de alta resolução para o zoom.
    val bmp by produceState<android.graphics.Bitmap?>(null, r.id) {
        value = withContext(Dispatchers.IO) { ImageLoader.load(file, 1400) }
        withContext(Dispatchers.IO) { ImageLoader.load(file, 2560, useCache = false) }?.let { value = it }
    }
    var scale by remember { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    var box by remember { mutableStateOf(IntSize.Zero) }

    fun clampOffset(o: Offset, s: Float): Offset {
        val maxX = box.width * (s - 1) / 2
        val maxY = box.height * (s - 1) / 2
        return Offset(o.x.coerceIn(-maxX, maxX), o.y.coerceIn(-maxY, maxY))
    }

    Box(
        Modifier
            .fillMaxSize()
            .onSizeChanged { box = it }
            .pointerInput(r.id) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false)
                    do {
                        val event = awaitPointerEvent()
                        // Pinça sempre; arrastar só com zoom (sem zoom, o arrasto troca de foto).
                        if (event.changes.size > 1 || scale > 1.01f) {
                            val z = event.calculateZoom()
                            val pan = event.calculatePan()
                            scale = (scale * z).coerceIn(1f, 8f)
                            offset = clampOffset(offset + pan, scale)
                            event.changes.forEach { if (it.positionChanged()) it.consume() }
                        }
                    } while (event.changes.any { it.pressed })
                }
            }
            .pointerInput(r.id) {
                detectTapGestures(
                    onTap = { onTap() },
                    onDoubleTap = { p ->
                        if (scale > 1.01f) {
                            scale = 1f; offset = Offset.Zero
                        } else {
                            scale = 2.5f
                            offset = clampOffset(Offset((box.width / 2f - p.x) * 1.5f, (box.height / 2f - p.y) * 1.5f), 2.5f)
                        }
                    },
                )
            },
        contentAlignment = Alignment.Center,
    ) {
        val b = bmp
        if (b == null) CircularProgressIndicator(color = Color.White)
        else Image(
            b.asImageBitmap(), null,
            Modifier
                .fillMaxSize()
                .graphicsLayer {
                    scaleX = scale; scaleY = scale
                    translationX = offset.x; translationY = offset.y
                },
            contentScale = ContentScale.Fit,
        )
    }
}
