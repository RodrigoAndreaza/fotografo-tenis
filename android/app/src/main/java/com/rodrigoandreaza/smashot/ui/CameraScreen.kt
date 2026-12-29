package com.rodrigoandreaza.smashot.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.view.PreviewView
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.rodrigoandreaza.smashot.AppModel
import com.rodrigoandreaza.smashot.R
import com.rodrigoandreaza.smashot.billing.Purchases
import kotlinx.coroutines.delay

@Composable
fun CameraScreen(model: AppModel, onGallery: () -> Unit, onSettings: () -> Unit) {
    val context = LocalContext.current
    val owner = LocalLifecycleOwner.current
    var granted by remember {
        mutableStateOf(ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED)
    }
    var denied by remember { mutableStateOf(false) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        granted = ok
        denied = !ok
    }
    LaunchedEffect(Unit) { if (!granted) launcher.launch(Manifest.permission.CAMERA) }

    // Gira a captura junto com a tela (fora de uma sessão; durante a sessão a tela fica travada).
    val configuration = LocalConfiguration.current
    val rotation = remember(configuration) { ContextCompat.getDisplayOrDefault(context).rotation }
    LaunchedEffect(rotation) { if (!model.armed) model.camera.setRotation(rotation) }

    // Se a análise parar de atualizar, limpa o esqueleto em vez de deixá-lo congelado.
    LaunchedEffect(Unit) {
        while (true) {
            delay(500)
            model.clearStaleStats()
        }
    }

    var viewSize by remember { mutableStateOf(Size.Zero) }
    DisposableEffect(viewSize) {
        model.toPreview = { p, w, h ->
            val r = fitRect(w, h, viewSize)
            if (r.width <= 0f) null else (r.left + p.x.toFloat() * r.width) to (r.top + p.y.toFloat() * r.height)
        }
        onDispose { model.toPreview = null }
    }

    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .background(Color.Black)
            .onSizeChanged { viewSize = Size(it.width.toFloat(), it.height.toFloat()) }
    ) {
        val portrait = maxHeight > maxWidth
        if (granted) {
            AndroidView(
                factory = { ctx ->
                    PreviewView(ctx).apply {
                        scaleType = PreviewView.ScaleType.FIT_CENTER
                        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
                        model.camera.bind(owner, this, rotation) { ok -> model.cameraReady = ok }
                    }
                },
                modifier = Modifier.fillMaxSize(),
            )
        }
        if (model.showSkeleton) OverlayView(model.stats)
        if (model.flash) Box(Modifier.fillMaxSize().background(Color.White.copy(alpha = 0.35f)))

        Box(Modifier.fillMaxSize().safeDrawingPadding().padding(16.dp)) {
            if (portrait) PortraitControls(model, onGallery, onSettings) else LandscapeControls(model, onGallery, onSettings)
        }

        if (denied && !granted) {
            Column(
                Modifier
                    .align(Alignment.Center)
                    .padding(24.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(Color.Black.copy(alpha = 0.85f))
                    .padding(16.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(stringResource(R.string.camera_denied), color = Color.White, textAlign = TextAlign.Center)
                Button(onClick = { launcher.launch(Manifest.permission.CAMERA) }) { Text(stringResource(R.string.camera_allow)) }
                Text(
                    stringResource(R.string.camera_settings),
                    color = BrandLime,
                    modifier = Modifier.clickable {
                        context.startActivity(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
                        )
                    },
                )
            }
        }
    }
}

@Composable
private fun PortraitControls(model: AppModel, onGallery: () -> Unit, onSettings: () -> Unit) {
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
            if (model.showHUD) ScoreHUD(model.stats, model.settings.shutter, model.camera.manualExposure)
            Spacer(Modifier.weight(1f))
            RoundButton(onSettings) { Icon(Icons.Filled.Tune, stringResource(R.string.settings), tint = Color.White) }
        }
        Spacer(Modifier.weight(1f))
        StatusBox(model)
        Row(Modifier.fillMaxWidth().padding(horizontal = 24.dp), verticalAlignment = Alignment.CenterVertically) {
            RoundButton(onGallery) { Icon(Icons.Filled.PhotoLibrary, stringResource(R.string.gallery), tint = Color.White) }
            Spacer(Modifier.weight(1f))
            RecordButton(model.armed) { model.toggleArmed() }
            Spacer(Modifier.weight(1f))
            Spacer(Modifier.size(52.dp))
        }
    }
}

@Composable
private fun LandscapeControls(model: AppModel, onGallery: () -> Unit, onSettings: () -> Unit) {
    Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.Top) {
        if (model.showHUD) ScoreHUD(model.stats, model.settings.shutter, model.camera.manualExposure)
        Spacer(Modifier.weight(1f))
        Column(Modifier.fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
            RoundButton(onSettings) { Icon(Icons.Filled.Tune, stringResource(R.string.settings), tint = Color.White) }
            Spacer(Modifier.weight(1f))
            RecordButton(model.armed) { model.toggleArmed() }
            StatusBox(model)
            Spacer(Modifier.weight(1f))
            RoundButton(onGallery) { Icon(Icons.Filled.PhotoLibrary, stringResource(R.string.gallery), tint = Color.White) }
        }
    }
}

@Composable
private fun RoundButton(onClick: () -> Unit, content: @Composable () -> Unit) {
    Box(
        Modifier
            .size(52.dp)
            .clip(CircleShape)
            .background(Scrim)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { content() }
}

@Composable
private fun RecordButton(armed: Boolean, onClick: () -> Unit) {
    val label = stringResource(R.string.start_stop)
    Box(
        Modifier
            .size(78.dp)
            .border(BorderStroke(4.dp, Color.White), CircleShape)
            .clip(CircleShape)
            .clickable(onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        if (armed) Box(Modifier.size(32.dp).clip(RoundedCornerShape(6.dp)).background(Color.Red))
        else Box(Modifier.size(64.dp).clip(CircleShape).background(Color.Red))
    }
}

@Composable
private fun StatusBox(model: AppModel) {
    val s = model.settings
    val text = when {
        !model.armed -> stringResource(R.string.ready)
        s.calibrationMode -> pluralStringResource(R.plurals.status_calibrating, model.simulatedShots, model.simulatedShots)
        else -> pluralStringResource(R.plurals.status_shooting, model.sessionShots, model.sessionShots)
    }
    Column(
        Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(Scrim)
            .padding(6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(text, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
        if (model.armed && !s.calibrationMode) {
            Text(
                stringResource(R.string.session_counter, model.store.keptThisSession, model.store.discardedThisSession),
                color = Color.White.copy(alpha = 0.7f), fontSize = 12.sp, textAlign = TextAlign.Center,
            )
            if (!model.purchases.unlocked) {
                Text(
                    stringResource(R.string.free_counter, minOf(model.sessionShots, Purchases.FREE_LIMIT), Purchases.FREE_LIMIT),
                    color = BrandLime, fontSize = 12.sp, fontWeight = FontWeight.Bold,
                )
            }
        }
    }
}
