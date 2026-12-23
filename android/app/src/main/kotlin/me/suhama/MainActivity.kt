package me.suhama

import android.content.ContentValues
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val galleryChannel = "me.suhama/gallery"
    private val upscalerChannel = "me.suhama/upscaler"
    private val upscaler = MangaUpscaler()
    private val upscaleExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, galleryChannel)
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
                        runOnUiThread { result.success(true) }
                    } catch (error: Exception) {
                        runOnUiThread {
                            result.error("SAVE_FAILED", error.message ?: "Failed to save image", null)
                        }
                    }
                }.start()
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, upscalerChannel)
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
                                runOnUiThread { result.success(ok) }
                            } catch (error: Exception) {
                                runOnUiThread {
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
                            runOnUiThread { result.success(true) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        upscaleExecutor.shutdown()
        upscaler.releaseModel()
        super.onDestroy()
    }

    private fun saveImageToGallery(bytes: ByteArray, fileName: String, mimeType: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = applicationContext.contentResolver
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
            applicationContext,
            arrayOf(targetFile.absolutePath),
            arrayOf(mimeType),
            null,
        )
    }
}
