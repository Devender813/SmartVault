package com.example.smartvault

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Environment
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

// Local file descriptors only. No URI or playlist loading.
class LocalMedia(messenger: BinaryMessenger, private val cache: File) {
    private val channel = MethodChannel(messenger, "smartvault/media")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val cancelled = AtomicBoolean(false)

    init {
        channel.setMethodCallHandler { call, reply ->
            if (call.method == "cancel") {
                cancelled.set(true)
                reply.success(null)
            } else if (call.method == "probe" || call.method == "copy") {
                if (call.method == "copy") cancelled.set(false)
                worker.execute {
                    val extractor = MediaExtractor()
                    try {
                        val input = checked(requireNotNull(call.argument<String>("path")), false)
                        FileInputStream(input).use { extractor.setDataSource(it.fd) }
                        require(extractor.trackCount in 1..32)
                        val formats = (0 until extractor.trackCount).map { extractor.getTrackFormat(it) }
                        fun first(type: String) = formats.indexOfFirst {
                            it.getString(MediaFormat.KEY_MIME)?.startsWith(type) == true
                        }
                        val video = first("video/")
                        val audio = first("audio/")
                        val v = formats.getOrNull(video)
                        val a = formats.getOrNull(audio)
                        val duration = listOfNotNull(v, a).maxOfOrNull {
                            if (it.containsKey(MediaFormat.KEY_DURATION)) it.getLong(MediaFormat.KEY_DURATION) else 0L
                        } ?: 0L
                        require(duration in 1L..86400000000L)
                        val width = v?.getInteger(MediaFormat.KEY_WIDTH) ?: 0
                        val height = v?.getInteger(MediaFormat.KEY_HEIGHT) ?: 0
                        require(width in 0..8192 && height in 0..8192 && width.toLong() * height <= 16777216)
                        val fps = if (v != null && v.containsKey(MediaFormat.KEY_FRAME_RATE))
                            runCatching { v.getInteger(MediaFormat.KEY_FRAME_RATE).toString() }.getOrDefault("") else ""
                        val details = mapOf("video" to v?.getString(MediaFormat.KEY_MIME),
                            "audio" to a?.getString(MediaFormat.KEY_MIME), "width" to width,
                            "height" to height, "fps" to fps, "duration" to duration / 1000000.0)
                        if (call.method == "probe") {
                            main.post { reply.success(details) }
                        } else {
                            val out = checked(requireNotNull(call.argument<String>("out")), true)
                            val audioOnly = call.argument<Boolean>("audioOnly") == true
                            val mute = call.argument<Boolean>("mute") == true
                            val start = requireNotNull(call.argument<Int>("start")) * 1000000L
                            val end = requireNotNull(call.argument<Int>("end")) * 1000000L
                            require(start in 0L until duration && (end == 0L || end in (start + 1)..duration))
                            require(out.extension == if (audioOnly) "m4a" else "mp4")
                            val tracks = mutableListOf<Int>()
                            if (!audioOnly) {
                                require(details["video"] == "video/avc")
                                tracks.add(video)
                            }
                            if (audioOnly || (audio >= 0 && !mute)) {
                                require(details["audio"] == "audio/mp4a-latm")
                                tracks.add(audio)
                            }
                            val mux = MediaMuxer(out.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
                            try {
                                if (!audioOnly && v != null && v.containsKey("rotation-degrees"))
                                    mux.setOrientationHint(v.getInteger("rotation-degrees"))
                                val mapping = tracks.associateWith {
                                    extractor.selectTrack(it)
                                    mux.addTrack(formats[it])
                                }
                                mux.start()
                                if (start > 0) extractor.seekTo(start, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
                                val buffer = ByteBuffer.allocateDirect(8 * 1024 * 1024)
                                val info = MediaCodec.BufferInfo()
                                val origin = extractor.sampleTime
                                require(origin >= 0)
                                var written = 0L
                                while (extractor.sampleTrackIndex >= 0) {
                                    check(!cancelled.get())
                                    val time = extractor.sampleTime
                                    if (end > 0 && time >= end) break
                                    val flags = extractor.sampleFlags
                                    require((flags and MediaExtractor.SAMPLE_FLAG_ENCRYPTED) == 0)
                                    buffer.clear()
                                    val n = extractor.readSampleData(buffer, 0)
                                    require(n in 1..buffer.capacity())
                                    written += n
                                    require(written < 2147483648L)
                                    info.set(0, n, maxOf(0L, time - origin), flags and MediaExtractor.SAMPLE_FLAG_SYNC)
                                    mux.writeSampleData(mapping.getValue(extractor.sampleTrackIndex), buffer, info)
                                    if (!extractor.advance()) break
                                }
                                require(written > 0)
                                mux.stop()
                            } finally { mux.release() }
                            main.post { reply.success(null) }
                        }
                    } catch (_: Exception) {
                        main.post { reply.error("FORMAT", "Unsupported or inaccessible local media", null) }
                    } finally { extractor.release() }
                }
            } else reply.notImplemented()
        }
    }

    private fun checked(path: String, output: Boolean): File {
        val file = File(path)
        require(file.isAbsolute && file.isFile && file.canonicalPath == file.absolutePath)
        val shared = Environment.getExternalStorageDirectory().canonicalPath + File.separator
        require(path.startsWith(shared) || (!output && path.startsWith(cache.canonicalPath + File.separator)))
        if (output) require(file.parentFile?.name?.startsWith(".sv-convert-") == true && file.length() == 0L)
        return file
    }

    fun close() {
        channel.setMethodCallHandler(null)
        cancelled.set(true)
        worker.shutdown()
    }
}
