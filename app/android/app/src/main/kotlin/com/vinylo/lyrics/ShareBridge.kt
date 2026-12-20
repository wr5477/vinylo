package com.vinylo.lyrics

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/** Saves a share image to the photos, or hands it to Instagram (QA #76). */
class ShareBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val io = Executors.newSingleThreadExecutor()

    init {
        MethodChannel(messenger, "vinylo/share").setMethodCallHandler { call, result ->
            if (call.method == "hasInstagram") {
                val found = runCatching { activity.packageManager.getPackageInfo(INSTAGRAM, 0) }.isSuccess
                result.success(found)
                return@setMethodCallHandler
            }
            val path = call.argument<String>("path")
            if (path == null) {
                result.error("bad_args", "path is missing", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "saveImage" -> {
                    // Before Android 10 this needs the storage permission; the app offers the share sheet there.
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                        result.error("unsupported", "needs Android 10", null)
                    } else {
                        io.execute {
                            val error = runCatching { save(File(path)) }.exceptionOrNull()
                            activity.runOnUiThread {
                                if (error == null) result.success(null) else result.error("failed", error.message, null)
                            }
                        }
                    }
                }
                "instagram" -> try {
                    // share_plus declares this provider; it only serves its own cache folder.
                    val file = File(path).copyTo(File(activity.cacheDir, "share_plus/${File(path).name}"), overwrite = true)
                    val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.flutter.share_provider", file)
                    activity.startActivity(
                        Intent(Intent.ACTION_SEND)
                            .setType("image/png")
                            .setPackage(INSTAGRAM)
                            .putExtra(Intent.EXTRA_STREAM, uri)
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
                    )
                    result.success(null)
                } catch (e: Exception) {
                    result.error("no_app", e.message, null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun save(file: File) {
        val resolver = activity.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, file.name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/Vinylo")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: throw IllegalStateException("could not create the image")
        try {
            resolver.openOutputStream(uri)!!.use { out -> file.inputStream().use { it.copyTo(out) } }
            resolver.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }

    fun dispose() = io.shutdown()

    private companion object {
        const val INSTAGRAM = "com.instagram.android"
    }
}
