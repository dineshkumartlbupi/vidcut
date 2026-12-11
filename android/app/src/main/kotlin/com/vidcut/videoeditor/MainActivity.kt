package com.vidcut.videoeditor

import android.Manifest
import android.content.ContentUris
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.ThumbnailUtils
import android.os.Build
import android.provider.MediaStore
import android.util.Log
import android.util.Size
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.vidcut.videoeditor/media_engine"
    private val TAG = "VidCutMediaEngine"
    private val PERM_REQUEST_CODE = 9001
    private val AUDIO_PERM_REQUEST_CODE = 9002
    private var pendingMediaResult: MethodChannel.Result? = null
    private var pendingAudioResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "muxVideoAndAudio" -> {
                    val videoPath = call.argument<String>("videoPath")
                    val audioPath = call.argument<String>("audioPath")
                    val outputPath = call.argument<String>("outputPath")
                    val removeOriginalAudio = call.argument<Boolean>("removeOriginalAudio") ?: false

                    if (videoPath == null || outputPath == null) {
                        result.error("INVALID_ARGS", "videoPath and outputPath required", null)
                        return@setMethodCallHandler
                    }

                    Thread {
                        try {
                            val success = processMuxing(videoPath, audioPath, outputPath, removeOriginalAudio)
                            runOnUiThread {
                                if (success) {
                                    result.success(outputPath)
                                } else {
                                    result.error("MUX_FAILED", "Failed to mux video and audio", null)
                                }
                            }
                        } catch (e: Exception) {
                            Log.e(TAG, "Error in processMuxing", e)
                            runOnUiThread {
                                result.error("MUX_EXCEPTION", e.message, null)
                            }
                        }
                    }.start()
                }
                "extractAudioFromVideo" -> {
                    val videoPath = call.argument<String>("videoPath")
                    val outputPath = call.argument<String>("outputPath")

                    if (videoPath == null || outputPath == null) {
                        result.error("INVALID_ARGS", "videoPath and outputPath required", null)
                        return@setMethodCallHandler
                    }

                    Thread {
                        try {
                            val success = processExtractAudio(videoPath, outputPath)
                            runOnUiThread {
                                if (success) {
                                    result.success(outputPath)
                                } else {
                                    result.error("EXTRACT_FAILED", "No audio track found in video", null)
                                }
                            }
                        } catch (e: Exception) {
                            Log.e(TAG, "Error in processExtractAudio", e)
                            runOnUiThread {
                                result.error("EXTRACT_EXCEPTION", e.message, null)
                            }
                        }
                    }.start()
                }
                "getGalleryMedia" -> {
                    if (hasMediaPermissions()) {
                        fetchGalleryMediaAsync(result)
                    } else {
                        pendingMediaResult = result
                        requestMediaPermissions()
                    }
                }
                "getDeviceAudio" -> {
                    if (hasAudioPermission()) {
                        fetchDeviceAudioAsync(result)
                    } else {
                        pendingAudioResult = result
                        requestAudioPermission()
                    }
                }
                "getVideoThumbnail" -> {
                    val id = (call.argument<Number>("id"))?.toLong() ?: 0L
                    val path = call.argument<String>("path") ?: ""
                    Thread {
                        val thumbPath = getOrCreateVideoThumbnail(id, path)
                        runOnUiThread {
                            result.success(thumbPath)
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun processMuxing(
        videoPath: String,
        audioPath: String?,
        outputPath: String,
        removeOriginalAudio: Boolean
    ): Boolean {
        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()
        if (outputFile.exists()) {
            outputFile.delete()
        }

        val videoExtractor = MediaExtractor()
        videoExtractor.setDataSource(videoPath)

        var videoTrackIndex = -1
        var originalAudioTrackIndex = -1

        for (i in 0 until videoExtractor.trackCount) {
            val format = videoExtractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
            if (mime.startsWith("video/") && videoTrackIndex == -1) {
                videoTrackIndex = i
            } else if (mime.startsWith("audio/") && originalAudioTrackIndex == -1) {
                originalAudioTrackIndex = i
            }
        }

        if (videoTrackIndex == -1) {
            videoExtractor.release()
            return false
        }

        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        videoExtractor.selectTrack(videoTrackIndex)
        val videoFormat = videoExtractor.getTrackFormat(videoTrackIndex)
        val muxerVideoTrack = muxer.addTrack(videoFormat)

        var audioExtractor: MediaExtractor? = null
        var audioTrackIndex = -1
        var muxerAudioTrack = -1

        if (audioPath != null && File(audioPath).exists()) {
            try {
                val tempExtractor = MediaExtractor()
                tempExtractor.setDataSource(audioPath)
                for (i in 0 until tempExtractor.trackCount) {
                    val format = tempExtractor.getTrackFormat(i)
                    val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                    if (mime.startsWith("audio/")) {
                        try {
                            val track = muxer.addTrack(format)
                            audioTrackIndex = i
                            audioExtractor = tempExtractor
                            audioExtractor.selectTrack(i)
                            muxerAudioTrack = track
                        } catch (e: Exception) {
                            Log.w(TAG, "Muxer does not support direct audio track for $mime: ${e.message}")
                        }
                        break
                    }
                }
                if (audioExtractor == null) {
                    tempExtractor.release()
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to read audio from $audioPath", e)
            }
        } else if (!removeOriginalAudio && originalAudioTrackIndex != -1) {
            try {
                videoExtractor.selectTrack(originalAudioTrackIndex)
                val audioFormat = videoExtractor.getTrackFormat(originalAudioTrackIndex)
                muxerAudioTrack = muxer.addTrack(audioFormat)
            } catch (e: Exception) {
                Log.w(TAG, "Failed to add original audio track: ${e.message}")
            }
        }

        muxer.start()

        val bufferSize = 1024 * 1024
        val buffer = ByteBuffer.allocate(bufferSize)
        val bufferInfo = MediaCodec.BufferInfo()

        // 1. Copy Video Track samples
        while (true) {
            bufferInfo.offset = 0
            bufferInfo.size = videoExtractor.readSampleData(buffer, 0)
            if (bufferInfo.size < 0) {
                break
            }
            if (videoExtractor.sampleTrackIndex == videoTrackIndex) {
                bufferInfo.presentationTimeUs = videoExtractor.sampleTime
                bufferInfo.flags = videoExtractor.sampleFlags
                muxer.writeSampleData(muxerVideoTrack, buffer, bufferInfo)
            }
            videoExtractor.advance()
        }

        // 2. Copy Audio Track samples
        if (audioExtractor != null && audioTrackIndex != -1 && muxerAudioTrack != -1) {
            while (true) {
                bufferInfo.offset = 0
                bufferInfo.size = audioExtractor.readSampleData(buffer, 0)
                if (bufferInfo.size < 0) {
                    break
                }
                bufferInfo.presentationTimeUs = audioExtractor.sampleTime
                bufferInfo.flags = audioExtractor.sampleFlags
                muxer.writeSampleData(muxerAudioTrack, buffer, bufferInfo)
                audioExtractor.advance()
            }
            audioExtractor.release()
        } else if (!removeOriginalAudio && originalAudioTrackIndex != -1 && muxerAudioTrack != -1) {
            videoExtractor.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
            while (true) {
                bufferInfo.offset = 0
                bufferInfo.size = videoExtractor.readSampleData(buffer, 0)
                if (bufferInfo.size < 0) {
                    break
                }
                if (videoExtractor.sampleTrackIndex == originalAudioTrackIndex) {
                    bufferInfo.presentationTimeUs = videoExtractor.sampleTime
                    bufferInfo.flags = videoExtractor.sampleFlags
                    muxer.writeSampleData(muxerAudioTrack, buffer, bufferInfo)
                }
                videoExtractor.advance()
            }
        }

        videoExtractor.release()
        try {
            muxer.stop()
            muxer.release()
        } catch (e: Exception) {
            Log.e(TAG, "Error stopping muxer", e)
        }

        return File(outputPath).exists() && File(outputPath).length() > 0
    }

    private fun processExtractAudio(videoPath: String, outputPath: String): Boolean {
        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()
        if (outputFile.exists()) {
            outputFile.delete()
        }

        val extractor = MediaExtractor()
        extractor.setDataSource(videoPath)

        var audioTrackIndex = -1
        for (i in 0 until extractor.trackCount) {
            val format = extractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
            if (mime.startsWith("audio/")) {
                audioTrackIndex = i
                break
            }
        }

        if (audioTrackIndex == -1) {
            extractor.release()
            return false
        }

        extractor.selectTrack(audioTrackIndex)
        val format = extractor.getTrackFormat(audioTrackIndex)

        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val muxerTrack = muxer.addTrack(format)
        muxer.start()

        val bufferSize = 1024 * 1024
        val buffer = ByteBuffer.allocate(bufferSize)
        val bufferInfo = MediaCodec.BufferInfo()

        while (true) {
            bufferInfo.offset = 0
            bufferInfo.size = extractor.readSampleData(buffer, 0)
            if (bufferInfo.size < 0) {
                break
            }
            bufferInfo.presentationTimeUs = extractor.sampleTime
            bufferInfo.flags = extractor.sampleFlags
            muxer.writeSampleData(muxerTrack, buffer, bufferInfo)
            extractor.advance()
        }

        extractor.release()
        try {
            muxer.stop()
            muxer.release()
        } catch (e: Exception) {
            Log.e(TAG, "Error stopping muxer in extractAudio", e)
        }

        return File(outputPath).exists() && File(outputPath).length() > 0
    }

    private fun requiredMediaPermissions(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            arrayOf(
                Manifest.permission.READ_MEDIA_VIDEO,
                Manifest.permission.READ_MEDIA_IMAGES
            )
        } else {
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
    }

    private fun hasMediaPermissions(): Boolean {
        return requiredMediaPermissions().all {
            ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestMediaPermissions() {
        ActivityCompat.requestPermissions(this, requiredMediaPermissions(), PERM_REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERM_REQUEST_CODE) {
            val pending = pendingMediaResult
            pendingMediaResult = null
            if (pending != null) {
                if (hasMediaPermissions() || grantResults.any { it == PackageManager.PERMISSION_GRANTED }) {
                    fetchGalleryMediaAsync(pending)
                } else {
                    pending.error("PERMISSION_DENIED", "Gallery permission denied", null)
                }
            }
        } else if (requestCode == AUDIO_PERM_REQUEST_CODE) {
            val pending = pendingAudioResult
            pendingAudioResult = null
            if (pending != null) {
                if (hasAudioPermission() || grantResults.any { it == PackageManager.PERMISSION_GRANTED }) {
                    fetchDeviceAudioAsync(pending)
                } else {
                    pending.error("PERMISSION_DENIED", "Audio permission denied", null)
                }
            }
        }
    }

    private fun requiredAudioPermission(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            arrayOf(Manifest.permission.READ_MEDIA_AUDIO)
        } else {
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
    }

    private fun hasAudioPermission(): Boolean {
        return requiredAudioPermission().all {
            ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestAudioPermission() {
        ActivityCompat.requestPermissions(this, requiredAudioPermission(), AUDIO_PERM_REQUEST_CODE)
    }

    private fun fetchDeviceAudioAsync(result: MethodChannel.Result) {
        Thread {
            val items = mutableListOf<Map<String, Any>>()
            try {
                val projection = arrayOf(
                    MediaStore.Audio.Media._ID,
                    MediaStore.Audio.Media.DATA,
                    MediaStore.Audio.Media.TITLE,
                    MediaStore.Audio.Media.ARTIST,
                    MediaStore.Audio.Media.DURATION
                )
                contentResolver.query(
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                    projection,
                    null,
                    null,
                    "${MediaStore.Audio.Media.DATE_ADDED} DESC"
                )?.use { cursor ->
                    val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
                    val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
                    val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
                    val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
                    val durCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)

                    var count = 0
                    while (cursor.moveToNext() && count < 300) {
                        val path = cursor.getString(dataCol) ?: continue
                        if (!File(path).exists()) continue
                        val dur = cursor.getLong(durCol)
                        if (dur <= 0) continue
                        items.add(
                            mapOf(
                                "id" to cursor.getLong(idCol).toString(),
                                "path" to path,
                                "title" to (cursor.getString(titleCol) ?: File(path).nameWithoutExtension),
                                "artist" to (cursor.getString(artistCol) ?: "Unknown Artist"),
                                "durationMs" to dur
                            )
                        )
                        count++
                    }
                }
                runOnUiThread { result.success(items) }
            } catch (e: Exception) {
                Log.e(TAG, "Error querying device audio", e)
                runOnUiThread { result.error("AUDIO_QUERY_ERROR", e.message, null) }
            }
        }.start()
    }

    private fun fetchGalleryMediaAsync(result: MethodChannel.Result) {
        Thread {
            val items = mutableListOf<Map<String, Any>>()
            try {
                // Query Videos
                val videoProjection = arrayOf(
                    MediaStore.Video.Media._ID,
                    MediaStore.Video.Media.DATA,
                    MediaStore.Video.Media.DISPLAY_NAME,
                    MediaStore.Video.Media.BUCKET_DISPLAY_NAME,
                    MediaStore.Video.Media.DURATION,
                    MediaStore.Video.Media.DATE_MODIFIED
                )
                contentResolver.query(
                    MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                    videoProjection,
                    null,
                    null,
                    "${MediaStore.Video.Media.DATE_MODIFIED} DESC"
                )?.use { cursor ->
                    val idCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media._ID)
                    val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATA)
                    val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DISPLAY_NAME)
                    val bucketCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.BUCKET_DISPLAY_NAME)
                    val durCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DURATION)
                    val dateCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATE_MODIFIED)

                    var count = 0
                    while (cursor.moveToNext() && count < 250) {
                        val path = cursor.getString(dataCol) ?: continue
                        if (!File(path).exists()) continue
                        items.add(
                            mapOf(
                                "id" to cursor.getLong(idCol),
                                "path" to path,
                                "title" to (cursor.getString(nameCol) ?: "Video"),
                                "bucket" to (cursor.getString(bucketCol) ?: "Recent"),
                                "isVideo" to true,
                                "durationMs" to cursor.getLong(durCol),
                                "dateModified" to cursor.getLong(dateCol)
                            )
                        )
                        count++
                    }
                }

                // Query Images
                val imageProjection = arrayOf(
                    MediaStore.Images.Media._ID,
                    MediaStore.Images.Media.DATA,
                    MediaStore.Images.Media.DISPLAY_NAME,
                    MediaStore.Images.Media.BUCKET_DISPLAY_NAME,
                    MediaStore.Images.Media.DATE_MODIFIED
                )
                contentResolver.query(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    imageProjection,
                    null,
                    null,
                    "${MediaStore.Images.Media.DATE_MODIFIED} DESC"
                )?.use { cursor ->
                    val idCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                    val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DATA)
                    val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME)
                    val bucketCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.BUCKET_DISPLAY_NAME)
                    val dateCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_MODIFIED)

                    var count = 0
                    while (cursor.moveToNext() && count < 250) {
                        val path = cursor.getString(dataCol) ?: continue
                        if (!File(path).exists()) continue
                        items.add(
                            mapOf(
                                "id" to cursor.getLong(idCol),
                                "path" to path,
                                "title" to (cursor.getString(nameCol) ?: "Photo"),
                                "bucket" to (cursor.getString(bucketCol) ?: "Recent"),
                                "isVideo" to false,
                                "durationMs" to 0L,
                                "dateModified" to cursor.getLong(dateCol)
                            )
                        )
                        count++
                    }
                }

                items.sortByDescending { (it["dateModified"] as? Long) ?: 0L }
                runOnUiThread { result.success(items) }
            } catch (e: Exception) {
                Log.e(TAG, "Error querying gallery media", e)
                runOnUiThread { result.error("QUERY_ERROR", e.message, null) }
            }
        }.start()
    }

    private fun getOrCreateVideoThumbnail(id: Long, path: String): String? {
        try {
            val thumbsDir = File(cacheDir, "thumbs")
            if (!thumbsDir.exists()) thumbsDir.mkdirs()
            val outFile = File(thumbsDir, "vid_$id.jpg")
            if (outFile.exists() && outFile.length() > 0) {
                return outFile.absolutePath
            }

            var bitmap: Bitmap? = null
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && id > 0) {
                try {
                    val uri = ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, id)
                    bitmap = contentResolver.loadThumbnail(uri, Size(240, 240), null)
                } catch (_: Exception) {}
            }
            if (bitmap == null && path.isNotEmpty()) {
                @Suppress("DEPRECATION")
                bitmap = ThumbnailUtils.createVideoThumbnail(path, MediaStore.Images.Thumbnails.MINI_KIND)
            }
            if (bitmap != null) {
                FileOutputStream(outFile).use { fos ->
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 80, fos)
                }
                bitmap.recycle()
                return outFile.absolutePath
            }
        } catch (e: Exception) {
            Log.e(TAG, "Thumbnail error for $id", e)
        }
        return null
    }
}
