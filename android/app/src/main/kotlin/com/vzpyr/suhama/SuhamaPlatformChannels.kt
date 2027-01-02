package com.vzpyr.suhama

import android.app.Activity
import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.util.Rational
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors
import kotlin.math.roundToInt

class SuhamaPlatformChannels(private val activity: Activity) {
    private val galleryChannel = "com.vzpyr.suhama/gallery"
    private val upscalerChannel = "com.vzpyr.suhama/upscaler"
    private val pipChannel = "com.vzpyr.suhama/pip"
    private val pipEventsChannel = "com.vzpyr.suhama/pip/events"
    private val upscaler = MangaUpscaler()
    private val upscaleExecutor = Executors.newSingleThreadExecutor()

    private var pipEventSink: EventChannel.EventSink? = null
    private var pipEnabled = false
    private var pipAspectWidth = 16
    private var pipAspectHeight = 9
    private var pipPlaying = false
    private var pipHasPlayback = false

    fun register(flutterEngine: FlutterEngine) {
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, galleryChannel)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveImage") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("bytes")
                val fileName = call.argument<String>("fileName")
                val mimeType = call.argument<String>("mimeType") ?: "image/png"
                if (bytes == null || bytes.isEmpty() || fileName.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing image data or file name", null)
                    return@setMethodCallHandler
                }
                Thread {
                    try {
                        saveImageToGallery(bytes, fileName, mimeType)
                        activity.runOnUiThread { result.success(true) }
                    } catch (error: Exception) {
                        activity.runOnUiThread {
                            result.error("SAVE_FAILED", error.message ?: "Failed to save image", null)
                        }
                    }
                }.start()
            }

        MethodChannel(messenger, upscalerChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "upscaleImage" -> {
                        val inputPath = call.argument<String>("inputPath")
                        val outputPath = call.argument<String>("outputPath")
                        val paramPath = call.argument<String>("paramPath")
                        val binPath = call.argument<String>("binPath")
                        val prepadding = call.argument<Int>("prepadding") ?: 18
                        val tileSize = call.argument<Int>("tileSize") ?: 256
                        if (inputPath.isNullOrBlank() ||
                            outputPath.isNullOrBlank() ||
                            paramPath.isNullOrBlank() ||
                            binPath.isNullOrBlank()
                        ) {
                            result.error("INVALID_ARGS", "Missing upscaler arguments", null)
                            return@setMethodCallHandler
                        }
                        upscaleExecutor.execute {
                            try {
                                val ok = upscaler.upscaleImage(
                                    inputPath,
                                    outputPath,
                                    paramPath,
                                    binPath,
                                    prepadding,
                                    tileSize,
                                )
                                activity.runOnUiThread { result.success(ok) }
                            } catch (error: Exception) {
                                activity.runOnUiThread {
                                    result.error(
                                        "UPSCALE_FAILED",
                                        error.message ?: "Could not upscale image",
                                        null,
                                    )
                                }
                            }
                        }
                    }
                    "releaseModel" -> {
                        upscaleExecutor.execute {
                            upscaler.releaseModel()
                            activity.runOnUiThread { result.success(true) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(messenger, pipChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSupported" -> result.success(isPipSupported())
                    "isInPip" -> result.success(isInPip())
                    "setEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val width = call.argument<Int>("width")
                        val height = call.argument<Int>("height")
                        if (width != null && width > 0 && height != null && height > 0) {
                            pipAspectWidth = width
                            pipAspectHeight = height
                        }
                        pipEnabled = enabled
                        applyPipParams()
                        result.success(isPipSupported())
                    }
                    "enter" -> result.success(enterPip())
                    "updatePlayback" -> {
                        val positionMs = call.argument<Number>("positionMs")?.toLong() ?: 0L
                        val durationMs = call.argument<Number>("durationMs")?.toLong() ?: 0L
                        val playing = call.argument<Boolean>("playing") ?: false
                        val changed = !pipHasPlayback || playing != pipPlaying
                        pipHasPlayback = true
                        pipPlaying = playing
                        if (changed && (pipEnabled || isInPip())) {
                            applyPipParams()
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(messenger, pipEventsChannel)
            .setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                        pipEventSink = events
                    }

                    override fun onCancel(arguments: Any?) {
                        pipEventSink = null
                    }
                },
            )
    }

    fun dispose() {
        upscaleExecutor.shutdown()
        upscaler.releaseModel()
        pipEventSink = null
    }

    fun onUserLeaveHint() {
        if (!isPipSupported() || !pipEnabled || !pipPlaying || isInPip()) {
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            enterPip()
        }
    }

    fun onPictureInPictureModeChanged(inPip: Boolean) {
        sendPipEvent(
            hashMapOf<String, Any>(
                "event" to if (inPip) "started" else "stopped",
            ),
        )
    }

    fun onPipAction(action: String) {
        if (action == "togglePlay") {
            sendPipEvent(
                hashMapOf<String, Any>(
                    "event" to "play",
                    "playing" to !pipPlaying,
                ),
            )
        }
    }

    private fun isInPip(): Boolean {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            activity.isInPictureInPictureMode
    }

    private fun isPipSupported(): Boolean {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            activity.packageManager.hasSystemFeature(
                PackageManager.FEATURE_PICTURE_IN_PICTURE,
            )
    }

    private fun sendPipEvent(event: Map<String, Any>) {
        pipEventSink?.success(event)
    }

    private fun enterPip(): Boolean {
        if (!isPipSupported() || isInPip()) {
            return false
        }
        val params = buildPipParams() ?: return false
        return try {
            activity.enterPictureInPictureMode(params)
        } catch (_: Exception) {
            false
        }
    }

    private fun applyPipParams() {
        if (!isPipSupported()) {
            return
        }
        val params = buildPipParams() ?: return
        try {
            activity.setPictureInPictureParams(params)
        } catch (_: Exception) {}
    }

    private fun buildPipParams(): PictureInPictureParams? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return null
        }
        val builder = PictureInPictureParams.Builder()
        var width = pipAspectWidth.coerceAtLeast(1)
        var height = pipAspectHeight.coerceAtLeast(1)
        var ratio = width.toDouble() / height.toDouble()
        if (ratio < MIN_PIP_ASPECT) {
            width = (height * MIN_PIP_ASPECT).roundToInt().coerceAtLeast(1)
            ratio = width.toDouble() / height.toDouble()
        } else if (ratio > MAX_PIP_ASPECT) {
            width = (height * MAX_PIP_ASPECT).roundToInt().coerceAtLeast(1)
            ratio = width.toDouble() / height.toDouble()
        }
        val divisor = gcd(width, height)
        builder.setAspectRatio(Rational(width / divisor, height / divisor))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(pipEnabled && pipPlaying)
            builder.setSeamlessResizeEnabled(true)
        }
        if (pipEnabled) {
            builder.setActions(listOf(playPauseAction()))
        }
        return builder.build()
    }

    private fun playPauseAction(): android.app.RemoteAction {
        val label = if (pipPlaying) "Pause" else "Play"
        val iconRes = if (pipPlaying) {
            android.R.drawable.ic_media_pause
        } else {
            android.R.drawable.ic_media_play
        }
        val intent = Intent(activity, PipActionReceiver::class.java).apply {
            action = PipActionReceiver.ACTION_TOGGLE_PLAY
        }
        val pendingIntent = PendingIntent.getBroadcast(
            activity,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val icon = Icon.createWithResource(activity, iconRes)
        return android.app.RemoteAction(icon, label, label, pendingIntent)
    }

    private fun gcd(a: Int, b: Int): Int {
        var x = a
        var y = b
        while (y != 0) {
            val t = x % y
            x = y
            y = t
        }
        return x.coerceAtLeast(1)
    }

    private fun saveImageToGallery(bytes: ByteArray, fileName: String, mimeType: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = activity.applicationContext.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Images.Media.MIME_TYPE, mimeType)
                put(
                    MediaStore.Images.Media.RELATIVE_PATH,
                    "${Environment.DIRECTORY_PICTURES}/Suhama",
                )
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Could not create gallery entry")
            try {
                resolver.openOutputStream(uri)?.use { stream ->
                    stream.write(bytes)
                    stream.flush()
                } ?: throw IllegalStateException("Could not open gallery output stream")
                val doneValues = ContentValues().apply {
                    put(MediaStore.Images.Media.IS_PENDING, 0)
                }
                resolver.update(uri, doneValues, null, null)
            } catch (error: Exception) {
                resolver.delete(uri, null, null)
                throw error
            }
            return
        }

        @Suppress("DEPRECATION")
        val picturesDir = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_PICTURES,
        )
        val suhamaDir = File(picturesDir, "Suhama")
        if (!suhamaDir.exists() && !suhamaDir.mkdirs()) {
            throw IllegalStateException("Could not create gallery directory")
        }
        val targetFile = File(suhamaDir, fileName)
        FileOutputStream(targetFile).use { stream ->
            stream.write(bytes)
            stream.flush()
        }
        MediaScannerConnection.scanFile(
            activity.applicationContext,
            arrayOf(targetFile.absolutePath),
            arrayOf(mimeType),
            null,
        )
    }

    private companion object {
        const val MIN_PIP_ASPECT = 0.418
        const val MAX_PIP_ASPECT = 2.39
    }
}
