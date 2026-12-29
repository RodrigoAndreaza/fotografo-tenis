@file:OptIn(ExperimentalMaterial3Api::class)

package com.rodrigoandreaza.smashot.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.LockOpen
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rodrigoandreaza.smashot.AppModel
import com.rodrigoandreaza.smashot.R
import com.rodrigoandreaza.smashot.billing.Purchases
import java.util.Locale
import kotlin.math.roundToInt

@Composable
fun SettingsScreen(model: AppModel, onClose: () -> Unit, onPaywall: () -> Unit) {
    val s = model.settings
    val p = model.purchases
    val store = model.store
    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
        Scaffold(
            topBar = {
                TopAppBar(
                    title = { Text(stringResource(R.string.settings)) },
                    actions = { TextButton(onClick = onClose) { Text(stringResource(R.string.ok), fontWeight = FontWeight.Bold) } },
                )
            },
        ) { pad ->
            Column(
                Modifier.padding(pad).verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Section(stringResource(R.string.smashot_full)) {
                    if (p.unlocked) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Filled.Verified, null, tint = BrandLime)
                            Text("  " + stringResource(R.string.full_unlocked), color = BrandLime)
                        }
                    } else {
                        Row(Modifier.fillMaxWidth().clickable(onClick = onPaywall).padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Filled.LockOpen, null, tint = BrandLime)
                            Text(
                                "  " + (p.price?.let { stringResource(R.string.unlock_full_price, it) } ?: stringResource(R.string.unlock_full)),
                                color = BrandLime,
                            )
                        }
                        TextButton(onClick = { p.restore() }, enabled = !p.busy) { Text(stringResource(R.string.restore)) }
                    }
                }
                if (!p.unlocked) Footer(stringResource(R.string.free_footer, Purchases.FREE_LIMIT))

                Section(stringResource(R.string.camera_section)) {
                    Text(stringResource(R.string.shutter))
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        for (d in listOf(250, 500, 1000, 2000)) {
                            FilterChip(
                                selected = (1 / s.shutter).roundToInt() == d,
                                onClick = { model.updateSettings { it.copy(shutter = 1.0 / d) } },
                                label = { Text("1/$d", fontSize = 12.sp) },
                            )
                        }
                    }
                    Stepper(stringResource(R.string.burst_count, s.burstCount), s.burstCount, 1, 5, 1) { v ->
                        model.updateSettings { it.copy(burstCount = v) }
                    }
                }
                if (model.cameraReady && !model.camera.manualExposure) Footer(stringResource(R.string.shutter_auto_note))

                Section(stringResource(R.string.decision)) {
                    Text(stringResource(R.string.threshold, (s.baseThreshold * 100).toInt()))
                    Slider(
                        value = s.baseThreshold.toFloat(), valueRange = 0.4f..0.9f,
                        onValueChange = { v -> model.updateSettings { it.copy(baseThreshold = v.toDouble()) } },
                    )
                    Text(stringResource(R.string.sensitivity, String.format(Locale.getDefault(), "%.1f", s.actionSensitivity)))
                    Slider(
                        value = s.actionSensitivity.toFloat(), valueRange = 0.5f..2f,
                        onValueChange = { v -> model.updateSettings { it.copy(actionSensitivity = v.toDouble()) } },
                    )
                }
                Footer(stringResource(R.string.decision_footer))

                Section(stringResource(R.string.photo_selection)) {
                    SwitchRow(stringResource(R.string.auto_curation), store.autoClean) { store.changeAutoClean(it) }
                    Stepper(stringResource(R.string.keep_best, store.keepCount), store.keepCount, 10, 100, 5, enabled = store.autoClean) {
                        store.setKeep(it)
                    }
                }
                Footer(stringResource(R.string.selection_footer))

                Section(stringResource(R.string.screen)) {
                    SwitchRow(stringResource(R.string.hud_panel), model.showHUD) { model.setHUD(it) }
                    SwitchRow(stringResource(R.string.skeleton), model.showSkeleton) { model.setSkeleton(it) }
                }
                Footer(stringResource(R.string.screen_footer))

                Section(null) {
                    SwitchRow(stringResource(R.string.calibration_mode), s.calibrationMode) { v ->
                        model.updateSettings { it.copy(calibrationMode = v) }
                    }
                }
                Footer(stringResource(R.string.calibration_footer))
            }
        }
    }
}

@Composable
private fun Section(title: String?, content: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (title != null) Text(title.uppercase(), color = Color.Gray, fontSize = 12.sp, fontWeight = FontWeight.Bold)
        content()
    }
}

@Composable
private fun Footer(text: String) = Text(text, color = Color.Gray, fontSize = 12.sp)

@Composable
private fun SwitchRow(label: String, value: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f))
        Switch(checked = value, onCheckedChange = onChange)
    }
}

@Composable
private fun Stepper(label: String, value: Int, min: Int, max: Int, step: Int, enabled: Boolean = true, onChange: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), color = if (enabled) Color.Unspecified else Color.Gray)
        IconButton(onClick = { onChange((value - step).coerceAtLeast(min)) }, enabled = enabled && value > min) {
            Icon(Icons.Filled.Remove, "-")
        }
        IconButton(onClick = { onChange((value + step).coerceAtMost(max)) }, enabled = enabled && value < max) {
            Icon(Icons.Filled.Add, "+")
        }
    }
}
