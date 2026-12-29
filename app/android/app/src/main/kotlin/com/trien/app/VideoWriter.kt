package com.trien.app

import android.media.MediaCodec
import android.media.MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Ghép các khung RGBA thành MP4 bằng bộ mã hóa H.264 của máy. Mỗi lúc một video. */
class VideoWriter(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "trien/video")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var job: Job? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val action: () -> Unit = when (call.method) {
            "start" -> {
                {
                    job?.close()
                    job = null
                    job = Job(call.argument("path")!!, call.argument("width")!!, call.argument("height")!!, call.argument("fps")!!)
                }
            }
            "frame" -> {
                { job!!.add(call.arguments as ByteArray) }
            }
            "finish" -> {
                {
                    val done = job!!
                    job = null
                    done.finish()
                }
            }
            "cancel" -> {
                {
                    job?.close()
                    job = null
                }
            }
            else -> return result.notImplemented()
        }
        worker.execute {
            val error = runCatching(action).exceptionOrNull()
            if (error != null) {
                runCatching { job?.close() }
                job = null
            }
            main.post {
                if (error == null) result.success(null) else result.error("video", error.javaClass.simpleName, null)
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        worker.execute { runCatching { job?.close() } }
        worker.shutdown()
    }

    private class Job(path: String, private val width: Int, private val height: Int, private val fps: Int) {
        private val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        private val muxer = MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        private val info = MediaCodec.BufferInfo()
        private var track = -1
        private var frames = 0

        init {
            val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
                setInteger(MediaFormat.KEY_COLOR_FORMAT, COLOR_FormatYUV420Flexible)
                setInteger(MediaFormat.KEY_BIT_RATE, 6_000_000)
                setInteger(MediaFormat.KEY_FRAME_RATE, fps)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
                // Khớp với công thức đổi màu trong `fill`.
                setInteger(MediaFormat.KEY_COLOR_STANDARD, MediaFormat.COLOR_STANDARD_BT709)
                setInteger(MediaFormat.KEY_COLOR_RANGE, MediaFormat.COLOR_RANGE_LIMITED)
                setInteger(MediaFormat.KEY_COLOR_TRANSFER, MediaFormat.COLOR_TRANSFER_SDR_VIDEO)
            }
            try {
                codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                codec.start()
            } catch (error: Exception) {
                close()
                throw error
            }
        }

        fun add(rgba: ByteArray) {
            require(rgba.size == width * height * 4)
            val index = input()
            fill(index, rgba)
            codec.queueInputBuffer(index, 0, width * height * 3 / 2, time(frames++), 0)
            drain(untilEnd = false)
        }

        fun finish() {
            try {
                codec.queueInputBuffer(input(), 0, 0, time(frames), MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                drain(untilEnd = true)
                muxer.stop()
            } finally {
                close()
            }
        }

        fun close() {
            runCatching { codec.release() }
            runCatching { muxer.release() }
        }

        private fun time(frame: Int) = frame * 1_000_000L / fps

        private fun input(): Int {
            repeat(100) {
                val index = codec.dequeueInputBuffer(20_000)
                if (index >= 0) return index
                drain(untilEnd = false)
            }
            error("Bộ mã hóa không nhận khung mới")
        }

        /** RGB sang YUV theo BT.709; mỗi ô 2 × 2 điểm chung một cặp màu. */
        private fun fill(index: Int, rgba: ByteArray) {
            val (luma, blue, red) = codec.getInputImage(index)!!.planes
            fun channel(at: Int) = rgba[at].toInt() and 0xff
            for (y in 0 until height) {
                var at = y * width * 4
                val row = y * luma.rowStride
                for (x in 0 until width) {
                    val value = (47 * channel(at) + 157 * channel(at + 1) + 16 * channel(at + 2) + 128 shr 8) + 16
                    luma.buffer.put(row + x * luma.pixelStride, value.toByte())
                    at += 4
                }
            }
            for (y in 0 until height / 2) {
                for (x in 0 until width / 2) {
                    val at = (y * width * 2 + x * 2) * 4
                    val (r, g, b) = Triple(channel(at), channel(at + 1), channel(at + 2))
                    val u = (-26 * r - 86 * g + 112 * b + 128 shr 8) + 128
                    val v = (112 * r - 102 * g - 10 * b + 128 shr 8) + 128
                    blue.buffer.put(y * blue.rowStride + x * blue.pixelStride, u.toByte())
                    red.buffer.put(y * red.rowStride + x * red.pixelStride, v.toByte())
                }
            }
        }

        private fun drain(untilEnd: Boolean) {
            var waits = 0
            while (true) {
                val index = codec.dequeueOutputBuffer(info, if (untilEnd) 20_000 else 0)
                when {
                    index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        track = muxer.addTrack(codec.outputFormat)
                        muxer.start()
                    }
                    index >= 0 -> {
                        val config = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                        if (info.size > 0 && !config) {
                            muxer.writeSampleData(track, codec.getOutputBuffer(index)!!, info)
                        }
                        codec.releaseOutputBuffer(index, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                    }
                    !untilEnd -> return
                    ++waits > 250 -> error("Bộ mã hóa không trả hết khung")
                }
            }
        }
    }
}
