package ir.asbpub.asbpub_app

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaPlayer
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.view.Surface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.util.ArrayDeque
import java.util.concurrent.Executors

/**
 * Zero-FFmpeg native bridge for `ir.asbpub.app/video_quote`:
 * - Looping ambient audio preview via [MediaPlayer]
 * - H.264/AAC MP4 export via [MediaCodec] + [MediaMuxer]
 * - Gallery export via [MediaStore.Video.Media]
 */
class AsbVideoQuoteBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "ir.asbpub.app/video_quote")
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()

    private var previewPlayer: MediaPlayer? = null
    private var encoderSession: EncoderSession? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "audioPlay" -> {
                val path = call.argument<String>("path")?.trim().orEmpty()
                val positionMs = (call.argument<Number>("positionMs")?.toInt() ?: 0).coerceAtLeast(0)
                val loop = call.argument<Boolean>("loop") ?: true
                val volume = (call.argument<Number>("volume")?.toFloat() ?: 0.85f).coerceIn(0f, 1f)
                handleAudioPlay(path, positionMs, loop, volume, result)
            }
            "audioPause" -> {
                try {
                    previewPlayer?.let {
                        if (it.isPlaying) it.pause()
                    }
                } catch (_: Throwable) {
                }
                result.success(null)
            }
            "audioStop" -> {
                stopPreviewAudio()
                result.success(null)
            }
            "encoderStart" -> {
                val outputPath = call.argument<String>("outputPath")?.trim().orEmpty()
                val width = call.argument<Number>("width")?.toInt() ?: 720
                val height = call.argument<Number>("height")?.toInt() ?: 1280
                val fps = (call.argument<Number>("fps")?.toInt() ?: 30).coerceIn(1, 60)
                val bitrate = (call.argument<Number>("bitrate")?.toInt() ?: 4_000_000).coerceAtLeast(500_000)
                val durationMs = (call.argument<Number>("durationMs")?.toLong() ?: 12_000L).coerceAtLeast(500L)
                val audioPath = call.argument<String>("audioPath")?.trim()?.takeIf { it.isNotEmpty() }
                if (outputPath.isEmpty()) {
                    result.error("INVALID_ARGS", "Missing outputPath", null)
                    return
                }
                executor.execute {
                    try {
                        encoderSession?.cancel()
                        encoderSession = null
                        val session = EncoderSession(
                            outputPath = outputPath,
                            width = width,
                            height = height,
                            fps = fps,
                            bitrate = bitrate,
                            durationUs = durationMs * 1000L,
                            audioPath = audioPath,
                        )
                        session.start()
                        encoderSession = session
                        mainHandler.post { result.success(null) }
                    } catch (t: Throwable) {
                        encoderSession?.cancel()
                        encoderSession = null
                        mainHandler.post {
                            result.error("ENCODER_START_FAILED", t.message ?: "Failed to start encoder", null)
                        }
                    }
                }
            }
            "encoderAddFrame" -> {
                val rgba = call.argument<ByteArray>("rgba")
                val ptsUs = call.argument<Number>("ptsUs")?.toLong() ?: 0L
                if (rgba == null || rgba.isEmpty()) {
                    result.error("INVALID_FRAME", "Missing RGBA bytes", null)
                    return
                }
                executor.execute {
                    val session = encoderSession
                    if (session == null) {
                        mainHandler.post {
                            result.error("NO_SESSION", "Encoder session is not active", null)
                        }
                        return@execute
                    }
                    try {
                        session.addFrame(rgba, ptsUs)
                        mainHandler.post { result.success(null) }
                    } catch (t: Throwable) {
                        session.cancel()
                        encoderSession = null
                        mainHandler.post {
                            result.error("ENCODER_FRAME_FAILED", t.message ?: "Failed to encode frame", null)
                        }
                    }
                }
            }
            "encoderFinish" -> {
                executor.execute {
                    val session = encoderSession
                    encoderSession = null
                    if (session == null) {
                        mainHandler.post {
                            result.error("NO_SESSION", "Encoder session is not active", null)
                        }
                        return@execute
                    }
                    try {
                        val out = session.finish()
                        mainHandler.post { result.success(out) }
                    } catch (t: Throwable) {
                        session.cancel()
                        mainHandler.post {
                            result.error("ENCODER_FINISH_FAILED", t.message ?: "Failed to finalize MP4", null)
                        }
                    }
                }
            }
            "encoderCancel" -> {
                executor.execute {
                    encoderSession?.cancel()
                    encoderSession = null
                    mainHandler.post { result.success(null) }
                }
            }
            "saveVideoToGallery" -> {
                val path = call.argument<String>("path")?.trim().orEmpty()
                val rawName = call.argument<String>("filename")?.trim().orEmpty()
                if (path.isEmpty()) {
                    result.error("INVALID_PATH", "Missing video path", null)
                    return
                }
                saveVideoToGallery(path, rawName, result)
            }
            else -> result.notImplemented()
        }
    }

    private fun handleAudioPlay(
        path: String,
        positionMs: Int,
        loop: Boolean,
        volume: Float,
        result: MethodChannel.Result,
    ) {
        if (path.isEmpty() || !File(path).exists()) {
            result.error("AUDIO_NOT_FOUND", "Audio file not found", null)
            return
        }
        stopPreviewAudio()
        try {
            val mp = MediaPlayer().apply {
                setDataSource(path)
                isLooping = loop
                setVolume(volume, volume)
                setOnPreparedListener { player ->
                    try {
                        if (positionMs > 0 && player.duration > 0) {
                            player.seekTo(positionMs % player.duration)
                        }
                        player.start()
                    } catch (_: Throwable) {
                    }
                }
                setOnErrorListener { _, _, _ ->
                    stopPreviewAudio()
                    true
                }
                prepareAsync()
            }
            previewPlayer = mp
            result.success(null)
        } catch (t: Throwable) {
            stopPreviewAudio()
            result.error("AUDIO_PLAY_FAILED", t.message ?: "Failed to play preview audio", null)
        }
    }

    private fun stopPreviewAudio() {
        val mp = previewPlayer ?: return
        previewPlayer = null
        try {
            if (mp.isPlaying) mp.stop()
        } catch (_: Throwable) {
        }
        try {
            mp.release()
        } catch (_: Throwable) {
        }
    }

    private fun saveVideoToGallery(
        sourcePath: String,
        rawName: String,
        result: MethodChannel.Result,
    ) {
        val srcFile = File(sourcePath)
        if (!srcFile.exists() || srcFile.length() == 0L) {
            result.success(false)
            return
        }
        val base = rawName
            .replace(Regex("""[^A-Za-z0-9._-]"""), "-")
            .trim('-')
            .ifEmpty { "asb-quote-video" }
        val filename = if (base.lowercase().endsWith(".mp4")) base else "$base.mp4"

        executor.execute {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val values = ContentValues().apply {
                        put(MediaStore.Video.Media.DISPLAY_NAME, filename)
                        put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                        put(
                            MediaStore.Video.Media.RELATIVE_PATH,
                            "${Environment.DIRECTORY_MOVIES}/AsbPub",
                        )
                        put(MediaStore.Video.Media.IS_PENDING, 1)
                    }
                    val resolver = context.contentResolver
                    val uri = resolver.insert(
                        MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                        values,
                    ) ?: throw IllegalStateException("MediaStore insert returned null")
                    try {
                        resolver.openOutputStream(uri)?.use { out ->
                            FileInputStream(srcFile).use { input -> input.copyTo(out, 64 * 1024) }
                            out.flush()
                        } ?: throw IllegalStateException("Unable to open video output stream")
                        values.clear()
                        values.put(MediaStore.Video.Media.IS_PENDING, 0)
                        resolver.update(uri, values, null, null)
                    } catch (inner: Throwable) {
                        try {
                            resolver.delete(uri, null, null)
                        } catch (_: Throwable) {
                        }
                        throw inner
                    }
                } else {
                    @Suppress("DEPRECATION")
                    val moviesDir = Environment.getExternalStoragePublicDirectory(
                        Environment.DIRECTORY_MOVIES,
                    )
                    val targetDir = File(moviesDir, "AsbPub")
                    if (!targetDir.exists()) targetDir.mkdirs()
                    val dstFile = File(targetDir, filename)
                    FileInputStream(srcFile).use { input ->
                        FileOutputStream(dstFile).use { out ->
                            input.copyTo(out, 64 * 1024)
                            out.flush()
                        }
                    }
                    MediaScannerConnection.scanFile(
                        context,
                        arrayOf(dstFile.absolutePath),
                        arrayOf("video/mp4"),
                        null,
                    )
                }
                mainHandler.post { result.success(true) }
            } catch (_: Throwable) {
                mainHandler.post { result.success(false) }
            }
        }
    }

    fun release() {
        channel.setMethodCallHandler(null)
        stopPreviewAudio()
        executor.execute {
            encoderSession?.cancel()
            encoderSession = null
        }
        executor.shutdown()
    }

    private class EncoderSession(
        private val outputPath: String,
        private val width: Int,
        private val height: Int,
        private val fps: Int,
        private val bitrate: Int,
        private val durationUs: Long,
        private val audioPath: String?,
    ) {
        private var codec: MediaCodec? = null
        private var inputSurface: Surface? = null
        private var muxer: MediaMuxer? = null
        private var bitmap: Bitmap? = null
        private var audioExtractor: MediaExtractor? = null
        private var audioFormat: MediaFormat? = null
        private var audioSourceTrackIndex = -1

        private var videoTrackIndex = -1
        private var audioTrackIndex = -1
        private var muxerStarted = false

        private val bufferInfo = MediaCodec.BufferInfo()
        private val ptsQueue = ArrayDeque<Long>()
        private var lastWrittenVideoPtsUs = -1L
        private var released = false

        fun start() {
            val outFile = File(outputPath)
            outFile.parentFile?.mkdirs()
            if (outFile.exists()) outFile.delete()

            if (!audioPath.isNullOrEmpty() && File(audioPath).exists()) {
                val extractor = MediaExtractor()
                extractor.setDataSource(audioPath)
                for (i in 0 until extractor.trackCount) {
                    val fmt = extractor.getTrackFormat(i)
                    val mime = fmt.getString(MediaFormat.KEY_MIME).orEmpty()
                    if (mime.startsWith("audio/")) {
                        audioExtractor = extractor
                        audioFormat = fmt
                        audioSourceTrackIndex = i
                        extractor.selectTrack(i)
                        break
                    }
                }
                if (audioSourceTrackIndex < 0) {
                    extractor.release()
                }
            }

            val videoFormat = MediaFormat.createVideoFormat(
                MediaFormat.MIMETYPE_VIDEO_AVC,
                width,
                height,
            ).apply {
                setInteger(
                    MediaFormat.KEY_COLOR_FORMAT,
                    MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface,
                )
                setInteger(MediaFormat.KEY_BIT_RATE, bitrate)
                setInteger(MediaFormat.KEY_FRAME_RATE, fps)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 2)
            }

            val enc = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
            enc.configure(videoFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            val surface = enc.createInputSurface()
            enc.start()

            codec = enc
            inputSurface = surface
            muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        }

        fun addFrame(rgba: ByteArray, ptsUs: Long) {
            val bmp = bitmap ?: throw IllegalStateException("Bitmap disposed")
            val surface = inputSurface ?: throw IllegalStateException("Surface disposed")
            val expectedBytes = width * height * 4
            if (rgba.size < expectedBytes) {
                throw IllegalArgumentException("RGBA buffer too small: ${rgba.size} < $expectedBytes")
            }

            bmp.copyPixelsFromBuffer(ByteBuffer.wrap(rgba, 0, expectedBytes))
            ptsQueue.addLast(ptsUs)

            val canvas = surface.lockCanvas(null)
            try {
                canvas.drawBitmap(bmp, 0f, 0f, null)
            } finally {
                surface.unlockCanvasAndPost(canvas)
            }

            drainEncoder(endOfStream = false)
        }

        fun finish(): String {
            val enc = codec ?: throw IllegalStateException("Codec not initialized")
            enc.signalEndOfInputStream()
            drainEncoder(endOfStream = true)

            if (muxerStarted && audioTrackIndex >= 0 && audioExtractor != null) {
                muxAudioSamples()
            }

            val out = outputPath
            releaseResources()
            return out
        }

        private fun drainEncoder(endOfStream: Boolean) {
            val enc = codec ?: return
            val mx = muxer ?: return
            var eosWaitRetries = 0

            while (true) {
                val outIndex = enc.dequeueOutputBuffer(bufferInfo, if (endOfStream) 10_000L else 0L)
                when {
                    outIndex == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                        if (!endOfStream) break
                        eosWaitRetries++
                        if (eosWaitRetries > 200) break
                    }
                    outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        if (muxerStarted) {
                            throw IllegalStateException("MediaCodec output format changed twice")
                        }
                        videoTrackIndex = mx.addTrack(enc.outputFormat)
                        val aFmt = audioFormat
                        if (aFmt != null) {
                            audioTrackIndex = mx.addTrack(aFmt)
                        }
                        mx.start()
                        muxerStarted = true
                    }
                    outIndex >= 0 -> {
                        val encoded = enc.getOutputBuffer(outIndex)
                        if (encoded != null && bufferInfo.size > 0) {
                            if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
                                bufferInfo.size = 0
                            } else if (muxerStarted) {
                                val nextPts = if (ptsQueue.isNotEmpty()) {
                                    ptsQueue.removeFirst()
                                } else {
                                    lastWrittenVideoPtsUs + (1_000_000L / fps)
                                }
                                val safePts = if (nextPts <= lastWrittenVideoPtsUs) {
                                    lastWrittenVideoPtsUs + 1L
                                } else {
                                    nextPts
                                }
                                lastWrittenVideoPtsUs = safePts
                                bufferInfo.presentationTimeUs = safePts
                                encoded.position(bufferInfo.offset)
                                encoded.limit(bufferInfo.offset + bufferInfo.size)
                                mx.writeSampleData(videoTrackIndex, encoded, bufferInfo)
                            }
                        }
                        enc.releaseOutputBuffer(outIndex, false)
                        if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            break
                        }
                    }
                    else -> {
                        if (!endOfStream) break
                    }
                }
            }
        }

        private fun muxAudioSamples() {
            val extractor = audioExtractor ?: return
            val mx = muxer ?: return
            val maxInput = audioFormat?.let {
                if (it.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                    it.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
                } else {
                    64 * 1024
                }
            } ?: (64 * 1024)
            val buf = ByteBuffer.allocate(maxInput.coerceAtLeast(64 * 1024))
            val info = MediaCodec.BufferInfo()

            var loopOffsetUs = 0L
            var lastAudioPtsUs = -1L
            var lastSampleDeltaUs = 23_220L
            var loops = 0

            while (loops < 30) {
                buf.clear()
                val size = extractor.readSampleData(buf, 0)
                if (size < 0) {
                    loops++
                    loopOffsetUs = (lastAudioPtsUs.coerceAtLeast(0L)) + lastSampleDeltaUs
                    extractor.seekTo(0L, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                    continue
                }
                val sampleTime = extractor.sampleTime.coerceAtLeast(0L)
                val outPts = loopOffsetUs + sampleTime
                if (outPts >= durationUs) break

                if (lastAudioPtsUs >= 0L && outPts > lastAudioPtsUs) {
                    lastSampleDeltaUs = (outPts - lastAudioPtsUs).coerceIn(1_000L, 100_000L)
                }
                val safePts = if (outPts <= lastAudioPtsUs) lastAudioPtsUs + 1L else outPts
                lastAudioPtsUs = safePts

                info.offset = 0
                info.size = size
                info.presentationTimeUs = safePts
                info.flags = if ((extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                    MediaCodec.BUFFER_FLAG_KEY_FRAME
                } else {
                    0
                }
                buf.position(0)
                buf.limit(size)
                mx.writeSampleData(audioTrackIndex, buf, info)
                extractor.advance()
            }
        }

        fun cancel() {
            releaseResources()
            try {
                File(outputPath).delete()
            } catch (_: Throwable) {
            }
        }

        private fun releaseResources() {
            if (released) return
            released = true
            try {
                codec?.stop()
            } catch (_: Throwable) {
            }
            try {
                codec?.release()
            } catch (_: Throwable) {
            }
            codec = null
            try {
                inputSurface?.release()
            } catch (_: Throwable) {
            }
            inputSurface = null
            if (muxerStarted) {
                try {
                    muxer?.stop()
                } catch (_: Throwable) {
                }
            }
            try {
                muxer?.release()
            } catch (_: Throwable) {
            }
            muxer = null
            muxerStarted = false
            try {
                audioExtractor?.release()
            } catch (_: Throwable) {
            }
            audioExtractor = null
            bitmap?.recycle()
            bitmap = null
        }
    }
}
