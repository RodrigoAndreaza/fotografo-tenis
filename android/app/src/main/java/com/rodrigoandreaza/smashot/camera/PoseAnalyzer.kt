package com.rodrigoandreaza.smashot.camera

import androidx.annotation.OptIn
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.ImageProxy
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetectorOptions
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.PoseLandmark
import com.google.mlkit.vision.pose.defaults.PoseDetectorOptions
import com.rodrigoandreaza.smashot.core.Detected
import com.rodrigoandreaza.smashot.core.FrameObservation
import com.rodrigoandreaza.smashot.core.Joint
import com.rodrigoandreaza.smashot.core.PoseSelector
import com.rodrigoandreaza.smashot.core.Pt
import com.rodrigoandreaza.smashot.core.clamp01
import kotlin.math.abs

/**
 * Faz no Android o papel do Vision do iPhone: pose do corpo em todo quadro (ML Kit)
 * e qualidade do rosto a cada 3 quadros. Tudo roda no aparelho, sem internet.
 * Deve ser chamado sempre da mesma linha de execução (a da análise da câmera).
 */
class PoseAnalyzer {
    private val pose = PoseDetection.getClient(
        PoseDetectorOptions.Builder().setDetectorMode(PoseDetectorOptions.STREAM_MODE).build()
    )
    private val face = FaceDetection.getClient(
        FaceDetectorOptions.Builder()
            .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_FAST)
            .setClassificationMode(FaceDetectorOptions.CLASSIFICATION_MODE_ALL)
            .setMinFaceSize(0.05f)
            .build()
    )
    private val selector = PoseSelector(minConfidence = 0.5f, minMeanConfidence = 0.6f)
    private var frameCount = 0
    private var lastFaceQuality: Float? = null

    private val map = mapOf(
        PoseLandmark.NOSE to Joint.NOSE,
        PoseLandmark.LEFT_EYE to Joint.LEFT_EYE, PoseLandmark.RIGHT_EYE to Joint.RIGHT_EYE,
        PoseLandmark.LEFT_EAR to Joint.LEFT_EAR, PoseLandmark.RIGHT_EAR to Joint.RIGHT_EAR,
        PoseLandmark.LEFT_SHOULDER to Joint.LEFT_SHOULDER, PoseLandmark.RIGHT_SHOULDER to Joint.RIGHT_SHOULDER,
        PoseLandmark.LEFT_ELBOW to Joint.LEFT_ELBOW, PoseLandmark.RIGHT_ELBOW to Joint.RIGHT_ELBOW,
        PoseLandmark.LEFT_WRIST to Joint.LEFT_WRIST, PoseLandmark.RIGHT_WRIST to Joint.RIGHT_WRIST,
        PoseLandmark.LEFT_HIP to Joint.LEFT_HIP, PoseLandmark.RIGHT_HIP to Joint.RIGHT_HIP,
        PoseLandmark.LEFT_KNEE to Joint.LEFT_KNEE, PoseLandmark.RIGHT_KNEE to Joint.RIGHT_KNEE,
        PoseLandmark.LEFT_ANKLE to Joint.LEFT_ANKLE, PoseLandmark.RIGHT_ANKLE to Joint.RIGHT_ANKLE,
    )

    @OptIn(ExperimentalGetImage::class)
    fun analyze(proxy: ImageProxy, time: Double): FrameObservation {
        frameCount++
        val rotation = proxy.imageInfo.rotationDegrees
        val upright = rotation == 90 || rotation == 270
        val w = (if (upright) proxy.height else proxy.width).toDouble()
        val h = (if (upright) proxy.width else proxy.height).toDouble()
        val media = proxy.image ?: return FrameObservation(time, emptyMap(), null, null, w, h)
        val input = InputImage.fromMediaImage(media, rotation)

        // Pose: coordenadas da imagem em pé → normalizadas com origem embaixo (como no Vision).
        val candidate = HashMap<Joint, Detected>()
        runCatching { Tasks.await(pose.process(input)) }.getOrNull()?.let { p ->
            for (lm in p.allPoseLandmarks) {
                val j = map[lm.landmarkType] ?: continue
                candidate[j] = Detected(Pt(lm.position.x / w, 1 - lm.position.y / h), lm.inFrameLikelihood)
            }
            // O ML Kit não tem pescoço nem quadril central: meio dos ombros e meio dos quadris.
            mid(candidate, Joint.LEFT_SHOULDER, Joint.RIGHT_SHOULDER)?.let { candidate[Joint.NECK] = it }
            mid(candidate, Joint.LEFT_HIP, Joint.RIGHT_HIP)?.let { candidate[Joint.ROOT] = it }
        }
        val sel = selector.select(if (candidate.isEmpty()) emptyList() else listOf(candidate), w / h)

        if (frameCount % 3 == 0) {
            val faces = runCatching { Tasks.await(face.process(input)) }.getOrNull().orEmpty()
            val f = faces.maxByOrNull { it.boundingBox.width() }
            lastFaceQuality = f?.let {
                // Aproximação da "qualidade de captura do rosto" do Vision:
                // rosto grande, de frente e de olhos abertos vale mais.
                val size = clamp01((it.boundingBox.width() / w - 0.015) / 0.05)
                val frontal = clamp01(1 - abs(it.headEulerAngleY.toDouble()) / 45)
                val l = it.leftEyeOpenProbability
                val r = it.rightEyeOpenProbability
                val eyes = if (l != null && r != null) (l + r) / 2.0 else 0.7
                (0.15 + 0.7 * size * frontal * (0.4 + 0.6 * eyes)).toFloat()
            }
        }

        return FrameObservation(
            time = time,
            joints = sel.joints,
            bodyBox = sel.box,
            faceQuality = if (sel.box == null) null else lastFaceQuality,
            imageWidth = w,
            imageHeight = h,
        )
    }

    private fun mid(c: Map<Joint, Detected>, a: Joint, b: Joint): Detected? {
        val pa = c[a] ?: return null
        val pb = c[b] ?: return null
        return Detected(
            Pt((pa.point.x + pb.point.x) / 2, (pa.point.y + pb.point.y) / 2),
            minOf(pa.confidence, pb.confidence),
        )
    }

    fun close() {
        pose.close()
        face.close()
    }
}
