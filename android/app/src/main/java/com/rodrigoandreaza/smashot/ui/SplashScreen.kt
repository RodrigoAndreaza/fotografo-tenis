package com.rodrigoandreaza.smashot.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rodrigoandreaza.smashot.R
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Abertura animada, igual à do iPhone: o logo "dispara" como um obturador e
 * a bola do centro troca a cada disparo (tênis, beach tennis, pickleball, squash e pingue-pongue).
 */
@Composable
fun SplashScreen(onFinished: () -> Unit) {
    val balls = listOf(null, R.drawable.ball_beach_tennis, R.drawable.ball_pickleball, R.drawable.ball_squash, R.drawable.ball_ping_pong)
    val hold = 320L
    val shot = 210L
    var ballIndex by remember { mutableIntStateOf(0) }
    val spin = remember { Animatable(0f) }
    val scale = remember { Animatable(1f) }
    val flash = remember { Animatable(0f) }
    val textAlpha = remember { Animatable(0f) }
    val textOffset = remember { Animatable(12f) }

    LaunchedEffect(Unit) {
        coroutineScope {
            launch {
                delay(hold + shot)
                launch { textAlpha.animateTo(1f, spring(dampingRatio = 0.8f, stiffness = Spring.StiffnessLow)) }
                textOffset.animateTo(0f, spring(dampingRatio = 0.8f, stiffness = Spring.StiffnessLow))
            }
            for (i in 1 until balls.size) {
                delay(hold)
                launch { spin.animateTo(spin.value + 30f, tween((shot / 2).toInt(), easing = FastOutLinearInEasing)) }
                scale.animateTo(0.88f, tween((shot / 2).toInt(), easing = FastOutLinearInEasing))
                ballIndex = i
                launch {
                    flash.animateTo(0.35f, tween(50))
                    flash.animateTo(0f, tween(200))
                }
                launch { spin.animateTo(spin.value + 30f, tween((shot / 2).toInt(), easing = LinearOutSlowInEasing)) }
                launch { scale.animateTo(1f, spring(dampingRatio = 0.65f, stiffness = Spring.StiffnessMediumLow)) }
                delay(shot / 2)
            }
        }
        delay(600)
        onFinished()
    }

    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .background(LaunchBackground)
            .background(Brush.radialGradient(listOf(BrandLime.copy(alpha = 0.18f), Color.Transparent), radius = 900f)),
        contentAlignment = Alignment.Center,
    ) {
        val portrait = maxHeight > maxWidth
        val logo: @Composable () -> Unit = {
            Box(
                Modifier
                    .size(200.dp)
                    .graphicsLayer { rotationZ = spin.value; scaleX = scale.value; scaleY = scale.value }
            ) {
                Image(painterResource(R.drawable.launch_logo), null, Modifier.fillMaxSize())
                balls[ballIndex]?.let { Image(painterResource(it), null, Modifier.fillMaxSize()) }
            }
        }
        val texts: @Composable () -> Unit = {
            Column(
                Modifier.graphicsLayer { alpha = textAlpha.value; translationY = textOffset.value * density },
                horizontalAlignment = if (portrait) Alignment.CenterHorizontally else Alignment.Start,
            ) {
                Text("Smashot", color = Color.White, fontSize = 54.sp, fontWeight = FontWeight.Black)
                Text(stringResource(R.string.tagline), color = BrandLime, fontSize = 20.sp, fontWeight = FontWeight.Medium)
            }
        }
        if (portrait) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(22.dp)) { logo(); texts() }
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(28.dp)) { logo(); texts() }
        }
        Box(Modifier.fillMaxSize().background(Color.White.copy(alpha = flash.value)))
    }
}
