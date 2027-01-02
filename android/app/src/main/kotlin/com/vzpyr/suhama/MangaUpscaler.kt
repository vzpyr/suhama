package com.vzpyr.suhama

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import java.io.File
import java.io.FileOutputStream

class MangaUpscaler {
    companion object {
        init {
            System.loadLibrary("suhama_waifu2x")
        }
    }

    private external fun nativeReleaseModel()

    private external fun nativeUpscaleBitmap(
        srcBitmap: Bitmap,
        dstBitmap: Bitmap,
        paramPath: String,
        binPath: String,
        prepadding: Int,
        tileSize: Int,
    ): Boolean

    fun releaseModel() {
        nativeReleaseModel()
    }

    fun upscaleImage(
        inputPath: String,
        outputPath: String,
        paramPath: String,
        binPath: String,
        prepadding: Int,
        tileSize: Int,
    ): Boolean {
        val inputFile = File(inputPath)
        val paramFile = File(paramPath)
        val binFile = File(binPath)
        if (!inputFile.exists() || !paramFile.exists() || !binFile.exists()) {
            throw IllegalStateException("Missing input image or model files")
        }

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(inputPath, bounds)
        val checkW = bounds.outWidth
        val checkH = bounds.outHeight
        if (checkW <= 0 || checkH <= 0) {
            throw IllegalStateException("Could not decode input image")
        }
        if (checkW >= 1600 || checkH >= 2400 || checkW.toLong() * checkH.toLong() >= 2_800_000L) {
            return false
        }

        val decodeOptions = BitmapFactory.Options().apply {
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val rawBitmap = BitmapFactory.decodeFile(inputPath, decodeOptions)
            ?: throw IllegalStateException("Could not decode input image")
        val srcBitmap = if (rawBitmap.config == Bitmap.Config.ARGB_8888) {
            rawBitmap
        } else {
            val converted = rawBitmap.copy(Bitmap.Config.ARGB_8888, false)
                ?: throw IllegalStateException("Could not convert image format")
            rawBitmap.recycle()
            converted
        }

        val origW = srcBitmap.width
        val origH = srcBitmap.height
        val dstBitmap = Bitmap.createBitmap(origW * 2, origH * 2, Bitmap.Config.ARGB_8888)
        val tempFile = File("$outputPath.tmp")

        try {
            val ok = nativeUpscaleBitmap(
                srcBitmap,
                dstBitmap,
                paramPath,
                binPath,
                prepadding,
                tileSize,
            )
            if (!ok) {
                throw IllegalStateException("ncnn upscale failed")
            }

            tempFile.parentFile?.mkdirs()
            val compressFormat = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                Bitmap.CompressFormat.WEBP_LOSSY
            } else {
                Bitmap.CompressFormat.JPEG
            }
            FileOutputStream(tempFile).use { stream ->
                if (!dstBitmap.compress(compressFormat, 92, stream)) {
                    throw IllegalStateException("Could not encode upscaled image")
                }
                stream.flush()
            }
            val finalFile = File(outputPath)
            if (finalFile.exists()) {
                finalFile.delete()
            }
            if (!tempFile.renameTo(finalFile)) {
                tempFile.copyTo(finalFile, overwrite = true)
                tempFile.delete()
            }
            return true
        } catch (error: Exception) {
            if (tempFile.exists()) {
                tempFile.delete()
            }
            throw error
        } finally {
            dstBitmap.recycle()
            srcBitmap.recycle()
        }
    }
}
