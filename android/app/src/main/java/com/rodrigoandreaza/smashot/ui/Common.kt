package com.rodrigoandreaza.smashot.ui

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.graphics.Bitmap
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.produceState
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import com.rodrigoandreaza.smashot.R
import com.rodrigoandreaza.smashot.core.MomentCategory
import com.rodrigoandreaza.smashot.store.ImageLoader
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

val BrandLime = Color(0xFFD9F53D)
val LaunchBackground = Color(0xFF0A1B33)
val Scrim = Color.Black.copy(alpha = 0.55f)

@Composable
fun SmashotTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = BrandLime,
            onPrimary = Color.Black,
            secondary = BrandLime,
            onSecondary = Color.Black,
            background = Color(0xFF101418),
            surface = Color(0xFF101418),
        ),
        content = content,
    )
}

@Composable
fun MomentCategory.label(): String = stringResource(
    when (this) {
        MomentCategory.ACAO -> R.string.cat_acao
        MomentCategory.SAQUE -> R.string.cat_saque
        MomentCategory.MOVIMENTO -> R.string.cat_movimento
        MomentCategory.EXPRESSAO -> R.string.cat_expressao
        MomentCategory.GERAL -> R.string.cat_geral
    }
)

fun Context.findActivity(): Activity? {
    var c: Context? = this
    while (c is ContextWrapper) {
        if (c is Activity) return c
        c = c.baseContext
    }
    return null
}

/** Retângulo onde uma imagem de proporção w:h aparece "encaixada" (sem cortes) num espaço. */
fun fitRect(imageW: Double, imageH: Double, space: Size): Rect {
    if (imageW <= 0 || imageH <= 0 || space.width <= 0 || space.height <= 0) return Rect.Zero
    val s = minOf(space.width / imageW.toFloat(), space.height / imageH.toFloat())
    val w = imageW.toFloat() * s
    val h = imageH.toFloat() * s
    val left = (space.width - w) / 2
    val top = (space.height - h) / 2
    return Rect(left, top, left + w, top + h)
}

@Composable
fun rememberBitmap(file: File, maxPixel: Int): State<Bitmap?> =
    produceState<Bitmap?>(null, file.path, maxPixel) {
        value = withContext(Dispatchers.IO) { ImageLoader.load(file, maxPixel) }
    }
