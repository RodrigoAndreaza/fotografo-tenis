package com.rodrigoandreaza.smashot

import android.app.Application
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import androidx.camera.core.ImageProxy
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import com.rodrigoandreaza.smashot.billing.Purchases
import com.rodrigoandreaza.smashot.camera.CameraController
import com.rodrigoandreaza.smashot.camera.PoseAnalyzer
import com.rodrigoandreaza.smashot.core.Box
import com.rodrigoandreaza.smashot.core.EngineDecision
import com.rodrigoandreaza.smashot.core.EngineSettings
import com.rodrigoandreaza.smashot.core.Joint
import com.rodrigoandreaza.smashot.core.Pt
import com.rodrigoandreaza.smashot.core.ScoreBreakdown
import com.rodrigoandreaza.smashot.core.ScoringEngine
import com.rodrigoandreaza.smashot.store.PhotoContext
import com.rodrigoandreaza.smashot.store.PhotoStore
import java.util.UUID

/** Estado mostrado ao vivo na tela. */
data class LiveStats(
    val breakdown: ScoreBreakdown = ScoreBreakdown(),
    val joints: Map<Joint, Pt> = emptyMap(),
    /** Caixa do corpo normalizada, origem em cima à esquerda. */
    val bodyBox: Box? = null,
    val imageWidth: Double = 0.0,
    val imageHeight: Double = 0.0,
    val iso: Int = 0,
    val updated: Long = System.currentTimeMillis(),
)

class AppModel(app: Application) : AndroidViewModel(app) {
    val prefs = Prefs(app)
    val store = PhotoStore(app, prefs)
    val purchases = Purchases(app, prefs)
    val camera = CameraController(app)
    private val analyzer = PoseAnalyzer()
    private val engine = ScoringEngine()
    private val main = Handler(Looper.getMainLooper())
    private val power = app.getSystemService(Context.POWER_SERVICE) as PowerManager

    var stats by mutableStateOf(LiveStats())
    var cameraReady by mutableStateOf(false)
    var flash by mutableStateOf(false)
    var sessionShots by mutableIntStateOf(0)
    var simulatedShots by mutableIntStateOf(0)
    var freeLimitReached by mutableStateOf(false)
    var armed by mutableStateOf(false)
        private set

    var showHUD by mutableStateOf(prefs.showHUD)
        private set
    var showSkeleton by mutableStateOf(prefs.showSkeleton)
        private set
    var settings by mutableStateOf(prefs.settings)
        private set

    // Limite do plano grátis (lido na fila de análise).
    private val freeLock = Any()
    private var freeUsed = 0
    private var freeStopped = false

    private var frameIndex = 0
    /** Converte um ponto normalizado da imagem em pé para a tela do preview (definido pela UI). */
    @Volatile var toPreview: ((Pt, Double, Double) -> Pair<Float, Float>?)? = null

    init {
        camera.onFrame = { proxy -> analyze(proxy) }
        engine.settings = settings
        camera.setShutter(settings.shutter)
    }

    fun setHUD(v: Boolean) { showHUD = v; prefs.showHUD = v }
    fun setSkeleton(v: Boolean) { showSkeleton = v; prefs.showSkeleton = v }

    fun updateSettings(f: (EngineSettings) -> EngineSettings) {
        settings = f(settings)
        prefs.settings = settings
        pushSettings()
    }

    fun toggleArmed() = changeArmed(!armed)

    fun changeArmed(v: Boolean) {
        if (v == armed) return
        armed = v
        if (v) {
            engine.resetSession()
            store.beginSession()
            synchronized(freeLock) { freeUsed = 0; freeStopped = false }
            sessionShots = 0
            simulatedShots = 0
        } else {
            store.endSession()
        }
        pushSettings()
    }

    private fun pushSettings() {
        engine.settings = settings.copy(armed = armed)
        camera.setShutter(settings.shutter)
    }

    // MARK: Plano grátis

    /** Conta um disparo da sessão grátis. Ao passar do limite, encerra a sessão e mostra a venda. */
    private fun consumeFreeCapture(): Boolean {
        if (purchases.unlocked) return true
        val first: Boolean
        synchronized(freeLock) {
            if (freeUsed < Purchases.FREE_LIMIT) {
                freeUsed++
                return true
            }
            first = !freeStopped
            freeStopped = true
        }
        if (first) main.post {
            changeArmed(false)
            freeLimitReached = true
        }
        return false
    }

    // MARK: Fila de análise (cada quadro)

    private fun analyze(proxy: ImageProxy) {
        try {
            frameIndex++
            // Aparelho quente: analisa um quadro sim, outro não.
            if (power.currentThermalStatus >= PowerManager.THERMAL_STATUS_SEVERE && frameIndex % 2 == 0) return
            val t = proxy.imageInfo.timestamp / 1e9
            val obs = analyzer.analyze(proxy, t)
            val d = engine.process(obs)
            if (d.fire) trigger(d)

            d.focusPoint?.let { fp -> toPreview?.invoke(fp, obs.imageWidth, obs.imageHeight)?.let { (x, y) -> main.post { camera.focusAt(x, y) } } }

            if (frameIndex % 2 == 0 || d.fire) {
                val s = LiveStats(d.breakdown, obs.joints, d.bboxTopLeft, obs.imageWidth, obs.imageHeight, camera.currentIso)
                main.post { stats = s }
            }
        } finally {
            proxy.close()
        }
    }

    private fun trigger(d: EngineDecision) {
        val calibration = engine.settings.calibrationMode
        if (!calibration && !consumeFreeCapture()) return
        main.post {
            if (calibration) simulatedShots++ else sessionShots++
            flash = true
            main.postDelayed({ flash = false }, 120)
        }
        if (calibration) return

        val burstId = UUID.randomUUID().toString()
        val n = maxOf(1, d.burst)
        for (i in 0 until n) {
            val ctx = PhotoContext(
                id = UUID.randomUUID().toString(), burstId = burstId, score = d.breakdown.total,
                category = d.breakdown.category, bbox = d.bboxTopLeft, date = System.currentTimeMillis(),
            )
            main.postDelayed({
                val file = store.newPhotoFile(ctx.id)
                camera.capture(file) { ok -> if (ok) store.addPhoto(file, ctx) else file.delete() }
            }, 70L * i)
        }
    }

    /** Limpa o esqueleto se a análise parar de atualizar. */
    fun clearStaleStats() {
        val st = stats
        if ((st.breakdown.hasSubject || st.joints.isNotEmpty()) && System.currentTimeMillis() - st.updated > 800) {
            stats = LiveStats()
        }
    }

    override fun onCleared() {
        camera.stop()
        analyzer.close()
        purchases.close()
    }
}
