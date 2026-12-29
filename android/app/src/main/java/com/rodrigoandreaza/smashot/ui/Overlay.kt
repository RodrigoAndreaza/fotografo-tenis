package com.rodrigoandreaza.smashot.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rodrigoandreaza.smashot.LiveStats
import com.rodrigoandreaza.smashot.R
import com.rodrigoandreaza.smashot.core.Joint
import com.rodrigoandreaza.smashot.core.clamp01
import kotlin.math.roundToInt

private val bones = listOf(
    Joint.LEFT_SHOULDER to Joint.RIGHT_SHOULDER, Joint.LEFT_SHOULDER to Joint.LEFT_ELBOW, Joint.LEFT_ELBOW to Joint.LEFT_WRIST,
    Joint.RIGHT_SHOULDER to Joint.RIGHT_ELBOW, Joint.RIGHT_ELBOW to Joint.RIGHT_WRIST,
    Joint.LEFT_SHOULDER to Joint.LEFT_HIP, Joint.RIGHT_SHOULDER to Joint.RIGHT_HIP, Joint.LEFT_HIP to Joint.RIGHT_HIP,
    Joint.LEFT_HIP to Joint.LEFT_KNEE, Joint.LEFT_KNEE to Joint.LEFT_ANKLE, Joint.RIGHT_HIP to Joint.RIGHT_KNEE,
    Joint.RIGHT_KNEE to Joint.RIGHT_ANKLE, Joint.NECK to Joint.NOSE,
)

/** Esqueleto, caixa do jogador e linhas dos terços sobre o preview. */
@Composable
fun OverlayView(stats: LiveStats, modifier: Modifier = Modifier) {
    Canvas(modifier.fillMaxSize()) {
        if (stats.imageWidth <= 0) return@Canvas
        val r = fitRect(stats.imageWidth, stats.imageHeight, Size(size.width, size.height))
        val thin = Color.White.copy(alpha = 0.25f)
        for (k in 1..2) {
            val x = r.left + r.width * k / 3
            val y = r.top + r.height * k / 3
            drawLine(thin, Offset(x, r.top), Offset(x, r.bottom), 1.dp.toPx())
            drawLine(thin, Offset(r.left, y), Offset(r.right, y), 1.dp.toPx())
        }
        val color = if (stats.breakdown.total >= stats.breakdown.threshold) Color.Yellow else Color.Green
        fun at(j: Joint): Offset? = stats.joints[j]?.let {
            Offset(r.left + it.x.toFloat() * r.width, r.top + (1 - it.y.toFloat()) * r.height)
        }
        for ((a, b) in bones) {
            val pa = at(a) ?: continue
            val pb = at(b) ?: continue
            drawLine(color, pa, pb, 3.dp.toPx())
        }
        for (j in stats.joints.keys) at(j)?.let { drawCircle(color, 3.dp.toPx(), it) }
        stats.bodyBox?.let { b ->
            drawRect(
                Color.Yellow.copy(alpha = 0.7f),
                Offset(r.left + b.minX.toFloat() * r.width, r.top + b.minY.toFloat() * r.height),
                Size(b.width.toFloat() * r.width, b.height.toFloat() * r.height),
                style = Stroke(1.5.dp.toPx()),
            )
        }
    }
}

/** Painel com as notas de cada regra. */
@Composable
fun ScoreHUD(stats: LiveStats, shutter: Double, manual: Boolean) {
    val b = stats.breakdown
    Column(
        Modifier
            .width(196.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(Scrim)
            .padding(8.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Text(
            if (b.hasSubject) b.category.label().uppercase() else stringResource(R.string.no_player),
            color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold,
        )
        Bar(stringResource(R.string.total), b.total, marker = b.threshold, tint = Color.Yellow)
        Bar(stringResource(R.string.quality), b.quality)
        Bar(stringResource(R.string.moment), b.moment)
        HorizontalDivider(color = Color.White.copy(alpha = 0.3f))
        Bar(stringResource(R.string.composition), b.composition)
        Bar(stringResource(R.string.full_body), b.completeness)
        Bar(stringResource(R.string.size), b.size)
        Bar(stringResource(R.string.face), b.face)
        Bar(stringResource(R.string.extension), b.extensionScore)
        Bar(stringResource(R.string.wrist_speed), b.speed)
        Bar(stringResource(R.string.serve), b.serve)
        Bar(stringResource(R.string.blur_risk), b.blurPenalty, tint = Color.Red)
        Text(
            if (manual) stringResource(R.string.hud_exposure, (1 / shutter).roundToInt(), stats.iso)
            else stringResource(R.string.hud_exposure_auto, stats.iso),
            color = Color.White.copy(alpha = 0.7f), fontSize = 10.sp,
        )
    }
}

@Composable
private fun Bar(label: String, v: Double, marker: Double? = null, tint: Color = Color.Green) {
    val density = LocalDensity.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(label, color = Color.White, fontSize = 10.sp, maxLines = 1, modifier = Modifier.width(72.dp))
        Box(
            Modifier
                .weight(1f)
                .height(6.dp)
                .clip(RoundedCornerShape(3.dp))
                .background(Color.White.copy(alpha = 0.15f))
        ) {
            Box(
                Modifier
                    .fillMaxHeight()
                    .fillMaxWidth(clamp01(v).toFloat())
                    .clip(RoundedCornerShape(3.dp))
                    .background(tint)
            )
            if (marker != null) {
                Canvas(Modifier.fillMaxSize()) {
                    val x = size.width * clamp01(marker).toFloat()
                    drawLine(Color.White, Offset(x, 0f), Offset(x, size.height), with(density) { 2.dp.toPx() })
                }
            }
        }
        Text("${(v * 100).toInt()}", color = Color.White, fontSize = 10.sp, modifier = Modifier.width(24.dp))
    }
}

