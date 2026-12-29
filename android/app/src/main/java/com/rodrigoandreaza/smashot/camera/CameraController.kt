package com.rodrigoandreaza.smashot.camera

import android.content.Context
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.TotalCaptureResult
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.Range
import android.util.Size
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraControl
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.Camera2Interop
import androidx.camera.camera2.interop.CaptureRequestOptions
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.pow

/**
 * Câmera traseira com CameraX: preview, quadros para análise e fotos de ~12 MP.
 * Quando o aparelho permite (controle manual do sensor), mantém o obturador fixo
 * (1/1000 s por padrão) e corrige o ISO em malha fechada, como no iPhone.
 */
@OptIn(ExperimentalCamera2Interop::class)
class CameraController(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    val analysisExecutor = Executors.newSingleThreadExecutor()
    private val captureExecutor = Executors.newSingleThreadExecutor()

    private var camera: Camera? = null
    private var imageCapture: ImageCapture? = null
    private var analysis: ImageAnalysis? = null
    private var previewView: PreviewView? = null

    /** Cada quadro de análise (fila de análise). Quem recebe deve fechar o quadro. */
    var onFrame: ((ImageProxy) -> Unit)? = null

    // Exposição
    var manualExposure = false
        private set
    @Volatile var currentIso = 0
        private set
    @Volatile private var aeExposureNs = 0L
    @Volatile private var aeIso = 0
    @Volatile var lastLuma = -1.0
    private var shutterSeconds = 1.0 / 1000.0
    private var isoRange = Range(100, 3200)
    private var exposureRange = Range(100_000L, 100_000_000L)
    private var targetLuma = 0.0
    private var manualIso = 0.0
    private var boundAt = 0L
    private val exposureTick = object : Runnable {
        override fun run() {
            adjustExposure()
            main.postDelayed(this, 400)
        }
    }

    fun bind(owner: LifecycleOwner, view: PreviewView, rotation: Int, onReady: (Boolean) -> Unit) {
        previewView = view
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            val ok = runCatching { bindUseCases(future.get(), owner, view, rotation) }
                .onFailure { Log.e(TAG, "Falha ao abrir a câmera", it) }
                .getOrDefault(false)
            onReady(ok)
        }, ContextCompat.getMainExecutor(context))
    }

    private fun bindUseCases(provider: ProcessCameraProvider, owner: LifecycleOwner, view: PreviewView, rotation: Int): Boolean {
        provider.unbindAll()
        val ratio43 = AspectRatioStrategy(androidx.camera.core.AspectRatio.RATIO_4_3, AspectRatioStrategy.FALLBACK_RULE_AUTO)

        val previewBuilder = Preview.Builder()
            .setResolutionSelector(ResolutionSelector.Builder().setAspectRatioStrategy(ratio43).build())
        // Lê o que a exposição automática escolheu (base para o ISO manual).
        Camera2Interop.Extender(previewBuilder).setSessionCaptureCallback(object : CameraCaptureSession.CaptureCallback() {
            override fun onCaptureCompleted(session: CameraCaptureSession, request: CaptureRequest, result: TotalCaptureResult) {
                val exp = result.get(CaptureResult.SENSOR_EXPOSURE_TIME)
                val iso = result.get(CaptureResult.SENSOR_SENSITIVITY)
                if (exp != null && iso != null) {
                    aeExposureNs = exp
                    aeIso = iso
                }
            }
        })
        val preview = previewBuilder.build().also { it.setSurfaceProvider(view.surfaceProvider) }

        val analysisUse = ImageAnalysis.Builder()
            .setResolutionSelector(
                ResolutionSelector.Builder()
                    .setAspectRatioStrategy(ratio43)
                    .setResolutionStrategy(ResolutionStrategy(Size(640, 480), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER))
                    .build()
            )
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .setTargetRotation(rotation)
            .build()
        analysisUse.setAnalyzer(analysisExecutor) { proxy ->
            lastLuma = meanLuma(proxy)
            val cb = onFrame
            if (cb == null) proxy.close() else cb(proxy)
        }

        val selector = CameraSelector.DEFAULT_BACK_CAMERA
        val zsl = selector.filter(provider.availableCameraInfos).firstOrNull()?.isZslSupported ?: false
        val capture = ImageCapture.Builder()
            .setCaptureMode(if (zsl) ImageCapture.CAPTURE_MODE_ZERO_SHUTTER_LAG else ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY)
            .setResolutionSelector(
                ResolutionSelector.Builder()
                    .setAspectRatioStrategy(ratio43)
                    // ~12 MP: a maior foto sem entrar no modo lento de 50 MP.
                    .setResolutionStrategy(ResolutionStrategy(Size(4032, 3024), ResolutionStrategy.FALLBACK_RULE_CLOSEST_LOWER_THEN_HIGHER))
                    .build()
            )
            .setFlashMode(ImageCapture.FLASH_MODE_OFF)
            .setJpegQuality(95)
            .setTargetRotation(rotation)
            .build()

        val cam = provider.bindToLifecycle(owner, selector, preview, analysisUse, capture)
        camera = cam
        analysis = analysisUse
        imageCapture = capture

        val info = Camera2CameraInfo.from(cam.cameraInfo)
        val caps = info.getCameraCharacteristic(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES) ?: IntArray(0)
        manualExposure = caps.contains(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR)
        info.getCameraCharacteristic(CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE)?.let { isoRange = it }
        info.getCameraCharacteristic(CameraCharacteristics.SENSOR_INFO_EXPOSURE_TIME_RANGE)?.let { exposureRange = it }
        Log.i(TAG, "Câmera pronta. ZSL=$zsl manual=$manualExposure iso=$isoRange")

        targetLuma = 0.0
        manualIso = 0.0
        boundAt = System.currentTimeMillis()
        main.removeCallbacks(exposureTick)
        main.postDelayed(exposureTick, 1000)
        return true
    }

    fun stop() {
        main.removeCallbacks(exposureTick)
    }

    fun setRotation(rotation: Int) {
        imageCapture?.targetRotation = rotation
        analysis?.targetRotation = rotation
    }

    fun setShutter(seconds: Double) {
        main.post {
            if (manualIso > 0 && seconds != shutterSeconds) manualIso *= shutterSeconds / seconds
            shutterSeconds = seconds
        }
    }

    // MARK: Exposição manual (obturador fixo, ISO em malha fechada)

    private fun adjustExposure() {
        val cam = camera ?: return
        if (!manualExposure) {
            currentIso = aeIso
            return
        }
        val luma = lastLuma
        if (luma <= 0) return
        val target = shutterSeconds.coerceIn(exposureRange.lower / 1e9, exposureRange.upper / 1e9)
        if (manualIso <= 0) {
            // Primeira vez: parte do que a exposição automática escolheu.
            if (aeExposureNs <= 0 || aeIso <= 0 || System.currentTimeMillis() - boundAt < 800) return
            targetLuma = luma.coerceIn(90.0, 140.0)
            manualIso = aeIso * (aeExposureNs / 1e9) / target
        } else {
            val ratio = targetLuma / luma.coerceAtLeast(1.0)
            if (abs(ln(ratio) / ln(2.0)) > 0.12) manualIso *= ratio.pow(0.7)
        }
        manualIso = manualIso.coerceIn(isoRange.lower.toDouble(), isoRange.upper.toDouble())
        val opts = CaptureRequestOptions.Builder()
            .setCaptureRequestOption(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_OFF)
            .setCaptureRequestOption(CaptureRequest.SENSOR_EXPOSURE_TIME, (target * 1e9).toLong())
            .setCaptureRequestOption(CaptureRequest.SENSOR_SENSITIVITY, manualIso.toInt())
            .setCaptureRequestOption(CaptureRequest.SENSOR_FRAME_DURATION, 33_333_333L)
            .build()
        Camera2CameraControl.from(cam.cameraControl).setCaptureRequestOptions(opts)
        currentIso = manualIso.toInt()
    }

    private fun meanLuma(proxy: ImageProxy): Double {
        val plane = proxy.planes.firstOrNull() ?: return -1.0
        val buf = plane.buffer
        val rowStride = plane.rowStride
        val pixStride = plane.pixelStride
        var sum = 0L
        var n = 0
        var y = 0
        while (y < proxy.height) {
            var x = 0
            while (x < proxy.width) {
                val i = y * rowStride + x * pixStride
                if (i < buf.limit()) {
                    sum += buf.get(i).toInt() and 0xFF
                    n++
                }
                x += 8
            }
            y += 8
        }
        return if (n == 0) -1.0 else sum.toDouble() / n
    }

    // MARK: Foco

    private var lastFocus: Pair<Float, Float>? = null
    private var lastFocusAt = 0L

    /** Ponto em coordenadas da tela do preview (pixels da view). */
    fun focusAt(viewX: Float, viewY: Float) {
        val view = previewView ?: return
        val cam = camera ?: return
        val now = System.currentTimeMillis()
        val lf = lastFocus
        val moved = lf == null || abs(lf.first - viewX) > view.width * 0.12f || abs(lf.second - viewY) > view.height * 0.12f
        if (!moved && now - lastFocusAt < 3000) return
        if (now - lastFocusAt < 600) return
        lastFocus = viewX to viewY
        lastFocusAt = now
        val point = view.meteringPointFactory.createPoint(viewX, viewY)
        val action = FocusMeteringAction.Builder(point, FocusMeteringAction.FLAG_AF)
            .setAutoCancelDuration(3, TimeUnit.SECONDS)
            .build()
        runCatching { cam.cameraControl.startFocusAndMetering(action) }
    }

    // MARK: Disparo

    fun capture(file: File, onSaved: (Boolean) -> Unit) {
        val ic = imageCapture ?: return onSaved(false)
        val opts = ImageCapture.OutputFileOptions.Builder(file).build()
        ic.takePicture(opts, captureExecutor, object : ImageCapture.OnImageSavedCallback {
            override fun onImageSaved(output: ImageCapture.OutputFileResults) = onSaved(true)
            override fun onError(exception: ImageCaptureException) {
                Log.w(TAG, "Falha no disparo", exception)
                onSaved(false)
            }
        })
    }

    companion object {
        private const val TAG = "SmashotCamera"
    }
}
