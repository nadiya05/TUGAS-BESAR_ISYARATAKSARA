package com.example.isyarataksara

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.YuvImage
import android.media.AudioManager
import android.util.Log
import android.os.Handler
import android.os.Looper
import android.os.Bundle
import android.speech.tts.TextToSpeech
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarker
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import java.util.Locale

class MainActivity : FlutterActivity() {
    private val channelName = "isyarataksara/mediapipe_hands"
    private val ttsChannelName = "isyarataksara/tts"
    private val worker = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var handLandmarker: HandLandmarker? = null
    private var textToSpeech: TextToSpeech? = null
    private var ttsReady = false
    private data class PendingTtsCall(val text: String, val result: MethodChannel.Result)
    private val pendingTtsCalls = mutableListOf<PendingTtsCall>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler(::onMethodCall)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ttsChannelName)
            .setMethodCallHandler(::onTtsMethodCall)
    }

    private fun onTtsMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "stop" -> {
                mainHandler.post {
                    textToSpeech?.stop()
                    pendingTtsCalls.forEach { it.result.success(false) }
                    pendingTtsCalls.clear()
                    result.success(true)
                }
            }
            "speak" -> {
                val text = call.argument<String>("text")?.trim().orEmpty()
                if (text.isEmpty()) {
                    result.success(false)
                    return
                }
                mainHandler.post { speakWithNativeTts(text, result) }
            }
            else -> result.notImplemented()
        }
    }

    private fun speakWithNativeTts(text: String, result: MethodChannel.Result) {
        val current = textToSpeech
        if (current != null) {
            if (!ttsReady) {
                pendingTtsCalls.add(PendingTtsCall(text, result))
                return
            }
            current.stop()
            queueNativeSpeech(current, text, result, TextToSpeech.QUEUE_FLUSH)
            return
        }

        pendingTtsCalls.add(PendingTtsCall(text, result))
        textToSpeech = TextToSpeech(this) { status ->
            mainHandler.post {
                val tts = textToSpeech
                if (status != TextToSpeech.SUCCESS || tts == null) {
                    pendingTtsCalls.forEach { it.result.success(false) }
                    pendingTtsCalls.clear()
                    textToSpeech?.shutdown()
                    textToSpeech = null
                    ttsReady = false
                    return@post
                }

                val indonesian = Locale("id", "ID")
                val availability = tts.isLanguageAvailable(indonesian)
                var languageResult = if (availability >= TextToSpeech.LANG_AVAILABLE) {
                    tts.setLanguage(indonesian)
                } else {
                    TextToSpeech.LANG_NOT_SUPPORTED
                }
                if (languageResult < TextToSpeech.LANG_AVAILABLE) {
                    val indonesiaOnly = Locale("id")
                    if (tts.isLanguageAvailable(indonesiaOnly) >= TextToSpeech.LANG_AVAILABLE) {
                        languageResult = tts.setLanguage(indonesiaOnly)
                    }
                }
                if (languageResult < TextToSpeech.LANG_AVAILABLE) {
                    tts.setLanguage(Locale.getDefault())
                }
                tts.setSpeechRate(0.9f)
                tts.setPitch(1.0f)
                ttsReady = true
                val audioManager = getSystemService(AUDIO_SERVICE) as AudioManager
                if (audioManager.getStreamVolume(AudioManager.STREAM_MUSIC) == 0) {
                    Log.w("IsyaratAksaraTTS", "Volume media perangkat sedang mute.")
                }
                val queued = pendingTtsCalls.toList()
                pendingTtsCalls.clear()
                queued.forEachIndexed { index, pending ->
                    queueNativeSpeech(
                        tts,
                        pending.text,
                        pending.result,
                        if (index == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD,
                    )
                }
            }
        }
    }

    private fun queueNativeSpeech(
        tts: TextToSpeech,
        text: String,
        result: MethodChannel.Result,
        queueMode: Int,
    ) {
        val parameters = Bundle().apply {
            putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, 1.0f)
        }
        val status = tts.speak(
            text,
            queueMode,
            parameters,
            "isyarat_tts",
        )
        result.success(status == TextToSpeech.SUCCESS)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "initialize" -> worker.execute {
                try {
                    if (handLandmarker == null) {
                        val baseOptions = BaseOptions.builder()
                            .setModelAssetPath("hand_landmarker.task")
                            .build()
                        val options = HandLandmarker.HandLandmarkerOptions.builder()
                            .setBaseOptions(baseOptions)
                            .setRunningMode(RunningMode.IMAGE)
                            .setNumHands(2)
                            .setMinHandDetectionConfidence(0.5f)
                            .setMinHandPresenceConfidence(0.5f)
                            .build()
                        handLandmarker = HandLandmarker.createFromOptions(this, options)
                    }
                    mainHandler.post { result.success(null) }
                } catch (error: Throwable) {
                    mainHandler.post { result.error("MEDIAPIPE_INIT", error.message, null) }
                }
            }
            "detect" -> {
                val args = call.arguments as? Map<*, *>
                if (args == null) {
                    result.error("BAD_FRAME", "Payload frame tidak valid.", null)
                    return
                }
                worker.execute {
                    var bitmap: Bitmap? = null
                    var mpImage: com.google.mediapipe.framework.image.MPImage? = null
                    try {
                        val image = yuvToBitmap(args)
                        bitmap = orientBitmap(image, (args["rotation"] as Number).toInt())
                        image.recycle()
                        mpImage = BitmapImageBuilder(bitmap!!).build()
                        val detected = handLandmarker?.detect(mpImage!!)
                        val hands = detected?.landmarks().orEmpty().mapIndexed { index, landmarks ->
                            val handedness = detected?.handedness()?.getOrNull(index)
                                ?.firstOrNull()?.categoryName().orEmpty()
                            mapOf(
                                "handedness" to handedness,
                                "landmarks" to landmarks.map { point ->
                                    mapOf(
                                        "x" to point.x().toDouble(),
                                        "y" to point.y().toDouble(),
                                        "z" to point.z().toDouble(),
                                    )
                                },
                            )
                        }
                        mainHandler.post { result.success(hands) }
                    } catch (error: Throwable) {
                        mainHandler.post { result.error("MEDIAPIPE_DETECT", error.message, null) }
                    } finally {
                        mpImage?.close()
                        bitmap?.recycle()
                    }
                }
            }
            "dispose" -> worker.execute {
                handLandmarker?.close()
                handLandmarker = null
                mainHandler.post { result.success(null) }
            }
            else -> result.notImplemented()
        }
    }

    private fun yuvToBitmap(args: Map<*, *>): Bitmap {
        val width = (args["width"] as Number).toInt()
        val height = (args["height"] as Number).toInt()
        val y = args["y"] as ByteArray
        val u = args["u"] as ByteArray
        val v = args["v"] as ByteArray
        val yStride = (args["yRowStride"] as Number).toInt()
        val uStride = (args["uRowStride"] as Number).toInt()
        val uPixelStride = (args["uPixelStride"] as Number).toInt()
        val vStride = (args["vRowStride"] as Number).toInt()
        val vPixelStride = (args["vPixelStride"] as Number).toInt()
        require(width > 0 && height > 0 && width % 2 == 0 && height % 2 == 0) {
            "Ukuran frame YUV tidak valid: ${width}x${height}."
        }
        require(yStride >= width && uStride > 0 && vStride > 0 &&
            uPixelStride > 0 && vPixelStride > 0) {
            "Stride plane YUV tidak valid."
        }
        val nv21 = ByteArray(width * height + width * height / 2)
        var output = 0
        for (row in 0 until height) {
            val start = row * yStride
            require(start + width <= y.size) { "Plane luminansi frame tidak lengkap." }
            System.arraycopy(y, start, nv21, output, width)
            output += width
        }
        for (row in 0 until height / 2) {
            for (column in 0 until width / 2) {
                val uIndex = row * uStride + column * uPixelStride
                val vIndex = row * vStride + column * vPixelStride
                require(uIndex < u.size && vIndex < v.size) {
                    "Plane chrominansi frame tidak lengkap."
                }
                nv21[output++] = v[vIndex]
                nv21[output++] = u[uIndex]
            }
        }
        val jpeg = ByteArrayOutputStream()
        YuvImage(nv21, ImageFormat.NV21, width, height, null)
            .compressToJpeg(Rect(0, 0, width, height), 90, jpeg)
        return BitmapFactory.decodeByteArray(jpeg.toByteArray(), 0, jpeg.size())
            ?: error("Gagal mengonversi frame YUV ke bitmap.")
    }

    private fun orientBitmap(source: Bitmap, rotation: Int): Bitmap {
        val matrix = Matrix().apply {
            postRotate(rotation.toFloat())
        }
        return Bitmap.createBitmap(source, 0, 0, source.width, source.height, matrix, true)
    }

    override fun onDestroy() {
        handLandmarker?.close()
        handLandmarker = null
        textToSpeech?.stop()
        textToSpeech?.shutdown()
        textToSpeech = null
        ttsReady = false
        pendingTtsCalls.forEach { it.result.success(false) }
        pendingTtsCalls.clear()
        worker.shutdown()
        super.onDestroy()
    }
}
