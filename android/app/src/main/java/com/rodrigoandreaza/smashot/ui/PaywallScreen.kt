package com.rodrigoandreaza.smashot.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AllInclusive
import androidx.compose.material.icons.filled.Camera
import androidx.compose.material.icons.filled.Devices
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rodrigoandreaza.smashot.R
import com.rodrigoandreaza.smashot.billing.Purchases

/** Tela de venda da compra única. */
@Composable
fun PaywallScreen(purchases: Purchases, reachedLimit: Boolean, onClose: () -> Unit) {
    val activity = LocalContext.current.findActivity()
    LaunchedEffect(purchases.unlocked) { if (purchases.unlocked) onClose() }
    LaunchedEffect(Unit) { if (purchases.price == null) purchases.load() }

    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
        Box(Modifier.fillMaxSize().safeDrawingPadding()) {
            TextButton(onClick = onClose, modifier = Modifier.align(Alignment.TopStart)) { Text(stringResource(R.string.not_now)) }
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 48.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(22.dp),
            ) {
                Icon(Icons.Filled.Camera, null, Modifier.size(56.dp), tint = BrandLime)
                Text(stringResource(R.string.smashot_full), fontSize = 32.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
                if (reachedLimit) {
                    Text(stringResource(R.string.paywall_reached, Purchases.FREE_LIMIT), color = Color.Gray, textAlign = TextAlign.Center)
                }
                Column(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color.White.copy(alpha = 0.08f)).padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Benefit(Icons.Filled.AllInclusive, stringResource(R.string.benefit_unlimited))
                    Benefit(Icons.Filled.Verified, stringResource(R.string.benefit_once))
                    Benefit(Icons.Filled.Devices, stringResource(R.string.benefit_account))
                }
                Button(
                    onClick = { activity?.let { purchases.buy(it) } },
                    enabled = !purchases.busy,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = BrandLime, contentColor = Color.Black),
                ) {
                    if (purchases.busy) CircularProgressIndicator(Modifier.size(22.dp), color = Color.Black)
                    else Text(
                        purchases.price?.let { stringResource(R.string.unlock_for, it) } ?: stringResource(R.string.unlock_full),
                        fontWeight = FontWeight.Bold,
                    )
                }
                TextButton(onClick = { purchases.restore() }, enabled = !purchases.busy) { Text(stringResource(R.string.restore)) }
                Text(stringResource(R.string.paywall_footer, Purchases.FREE_LIMIT), color = Color.Gray, fontSize = 12.sp, textAlign = TextAlign.Center)
            }
        }
    }

    purchases.errorMessage?.let { msg ->
        AlertDialog(
            onDismissRequest = { purchases.errorMessage = null },
            title = { Text("Smashot") },
            text = { Text(msg) },
            confirmButton = { TextButton(onClick = { purchases.errorMessage = null }) { Text(stringResource(R.string.ok)) } },
        )
    }
}

@Composable
private fun Benefit(icon: ImageVector, text: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, tint = BrandLime)
        Text("  $text")
    }
}
