package com.rodrigoandreaza.smashot

import android.content.pm.ActivityInfo
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.rodrigoandreaza.smashot.core.PhotoRecord
import com.rodrigoandreaza.smashot.ui.CameraScreen
import com.rodrigoandreaza.smashot.ui.CropScreen
import com.rodrigoandreaza.smashot.ui.GalleryScreen
import com.rodrigoandreaza.smashot.ui.PaywallScreen
import com.rodrigoandreaza.smashot.ui.SettingsScreen
import com.rodrigoandreaza.smashot.ui.SmashotTheme
import com.rodrigoandreaza.smashot.ui.SplashScreen
import com.rodrigoandreaza.smashot.ui.ViewerScreen

private sealed interface Screen {
    data object Settings : Screen
    data object Paywall : Screen
    data object Gallery : Screen
    data class Viewer(val items: List<PhotoRecord>, val startId: String) : Screen
    data class Crop(val record: PhotoRecord) : Screen
}

class MainActivity : ComponentActivity() {
    private val model: AppModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { SmashotTheme { SmashotApp(model) } }
    }

    /** Durante a sessão: tela travada na orientação atual e sempre acesa. */
    fun lockForSession(armed: Boolean) {
        requestedOrientation = if (armed) ActivityInfo.SCREEN_ORIENTATION_LOCKED else ActivityInfo.SCREEN_ORIENTATION_FULL_USER
        if (armed) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun onStop() {
        super.onStop()
        // App em segundo plano: encerra a sessão (a câmera é liberada pelo sistema).
        model.changeArmed(false)
    }
}

@Composable
private fun SmashotApp(model: AppModel) {
    val stack = remember { mutableStateListOf<Screen>() }
    var showSplash by rememberSaveable { mutableStateOf(true) }
    val activity = androidx.compose.ui.platform.LocalContext.current as? MainActivity

    LaunchedEffect(model.armed) { activity?.lockForSession(model.armed) }
    BackHandler(enabled = stack.isNotEmpty()) { stack.removeAt(stack.lastIndex) }
    fun pop() { if (stack.isNotEmpty()) stack.removeAt(stack.lastIndex) }

    Box(Modifier.fillMaxSize()) {
        CameraScreen(model, onGallery = { stack.add(Screen.Gallery) }, onSettings = { stack.add(Screen.Settings) })
        for (s in stack.toList()) {
            when (s) {
                Screen.Settings -> SettingsScreen(model, onClose = ::pop, onPaywall = { stack.add(Screen.Paywall) })
                Screen.Paywall -> PaywallScreen(model.purchases, reachedLimit = false, onClose = ::pop)
                Screen.Gallery -> GalleryScreen(model.store, onClose = ::pop) { items, id -> stack.add(Screen.Viewer(items, id)) }
                is Screen.Viewer -> ViewerScreen(model.store, s.items, s.startId, onBack = ::pop) { stack.add(Screen.Crop(it)) }
                is Screen.Crop -> CropScreen(model.store, s.record, onBack = ::pop)
            }
        }
        if (model.freeLimitReached) {
            PaywallScreen(model.purchases, reachedLimit = true) { model.freeLimitReached = false }
        }
        if (showSplash) SplashScreen { showSplash = false }
    }
}
