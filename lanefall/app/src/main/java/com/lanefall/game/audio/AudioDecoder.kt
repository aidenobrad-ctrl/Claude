package com.lanefall.game.audio

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.util.Log
import com.lanefall.game.gen.MonoResampler
import java.io.Closeable
import java.io.IOException
import java.nio.ByteOrder
import kotlin.math.max
import kotlin.math.min

/** Interleaved 16-bit stereo PCM, read in chunks. */
interface PcmReader : Closeable {
    val sampleRate: Int
    /** Fills [out] with interleaved stereo samples; returns how many shorts were written (0 at the end). */
    fun read(out: ShortArray): Int
}

/**
 * Decodes any audio file Android can read (MP3, WAV, OGG/Vorbis/Opus, M4A/AAC,
 * FLAC...) with MediaExtractor + MediaCodec, starting at [startSec].
 * Output is always stereo 16-bit at the decoder's output rate.
 */
class DecoderStream(path: String, startSec: Double = 0.0) : PcmReader {
    private val extractor = MediaExtractor()
    private var codec: MediaCodec
    private val mime: String
    private val trackFormat: MediaFormat
    private val info = MediaCodec.BufferInfo()
    private var inputDone = false
    private var outputDone = false
    private var srcChannels: Int
    private var encoding = AudioFormat.ENCODING_PCM_16BIT
    override var sampleRate: Int
        private set
    /** Length of the track in seconds, if the file says. */
    val durationSec: Double
    private var skipUntilUs: Long
    /** End time of the audio decoded so far; a restarted codec resumes here. */
    private var decodedUntilUs: Long
    private var restarts = 0
    private var pending = ShortArray(0)
    private var pendingPos = 0
    private var pendingLen = 0
    private var closed = false

    init {
        extractor.setDataSource(path)
        var track = -1
        var format: MediaFormat? = null
        for (i in 0 until extractor.trackCount) {
            val f = extractor.getTrackFormat(i)
            if (f.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) { track = i; format = f; break }
        }
        if (track < 0 || format == null) {
            extractor.release()
            throw IOException("No audio track found")
        }
        extractor.selectTrack(track)
        mime = format.getString(MediaFormat.KEY_MIME)!!
        trackFormat = format
        sampleRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        srcChannels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        durationSec = if (format.containsKey(MediaFormat.KEY_DURATION)) format.getLong(MediaFormat.KEY_DURATION) / 1e6 else 0.0
        codec = try {
            MediaCodec.createDecoderByType(mime).also { it.configure(format, null, null, 0); it.start() }
        } catch (e: Exception) {
            extractor.release()
            throw IOException("This phone has no decoder for $mime", e)
        }
        val startUs = (startSec * 1e6).toLong()
        if (startUs > 0) extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
        skipUntilUs = max(0L, startUs)
        decodedUntilUs = skipUntilUs
        // Decode until the real output format is known (some codecs change it).
        prime()
    }

    private fun prime() {
        while (pendingLen == 0 && !outputDone) step()
    }

    /**
     * Runs one round of feeding input and draining output. If the codec fails
     * (some decoders do so now and then, especially when the phone is busy), it
     * is recreated and decoding resumes where it stopped.
     */
    private fun step() {
        try {
            stepOnce()
        } catch (e: IllegalStateException) { // includes MediaCodec.CodecException
            if (restarts >= MAX_RESTARTS) throw IOException("Android's audio decoder failed on this file", e)
            restarts++
            Log.w(TAG, "decoder failed at ${decodedUntilUs / 1e6} s; restarting ($restarts/$MAX_RESTARTS)", e)
            try { codec.stop() } catch (_: Exception) {}
            try { codec.release() } catch (_: Exception) {}
            codec = try {
                MediaCodec.createDecoderByType(mime).also { it.configure(trackFormat, null, null, 0); it.start() }
            } catch (e2: Exception) {
                throw IOException("Android's audio decoder failed on this file", e2)
            }
            extractor.seekTo(decodedUntilUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            skipUntilUs = decodedUntilUs
            inputDone = false
            outputDone = false
        }
    }

    private fun stepOnce() {
        if (!inputDone) {
            val inIdx = codec.dequeueInputBuffer(5000)
            if (inIdx >= 0) {
                val buf = codec.getInputBuffer(inIdx)!!
                val n = extractor.readSampleData(buf, 0)
                if (n < 0) {
                    codec.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    inputDone = true
                } else {
                    codec.queueInputBuffer(inIdx, 0, n, extractor.sampleTime, 0)
                    extractor.advance()
                }
            }
        }
        val outIdx = codec.dequeueOutputBuffer(info, 5000)
        when {
            outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                val f = codec.outputFormat
                sampleRate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                srcChannels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                encoding = if (f.containsKey(MediaFormat.KEY_PCM_ENCODING)) f.getInteger(MediaFormat.KEY_PCM_ENCODING) else AudioFormat.ENCODING_PCM_16BIT
            }
            outIdx >= 0 -> {
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                if (info.size > 0) {
                    val buf = codec.getOutputBuffer(outIdx)!!
                    buf.position(info.offset)
                    buf.limit(info.offset + info.size)
                    convert(buf, info.presentationTimeUs)
                }
                codec.releaseOutputBuffer(outIdx, false)
            }
        }
    }

    private fun bytesPerSample() = when (encoding) {
        AudioFormat.ENCODING_PCM_8BIT -> 1
        AudioFormat.ENCODING_PCM_FLOAT, AudioFormat.ENCODING_PCM_32BIT -> 4
        AudioFormat.ENCODING_PCM_24BIT_PACKED -> 3
        else -> 2
    }

    private fun convert(buf: java.nio.ByteBuffer, ptsUs: Long) {
        buf.order(ByteOrder.nativeOrder())
        val bps = bytesPerSample()
        val ch = max(1, srcChannels)
        val frames = buf.remaining() / (bps * ch)
        if (frames > 0) decodedUntilUs = max(decodedUntilUs, ptsUs + frames * 1_000_000L / sampleRate)
        var skipFrames = 0
        if (ptsUs < skipUntilUs) {
            skipFrames = ((skipUntilUs - ptsUs) * sampleRate / 1_000_000L).toInt()
            if (skipFrames >= frames) return
        }
        if (pending.size < frames * 2) pending = ShortArray(frames * 2)
        val base = buf.position()
        var o = 0
        for (f in skipFrames until frames) {
            val l = sampleAt(buf, base, (f * ch) * bps)
            val r = if (ch >= 2) sampleAt(buf, base, (f * ch + 1) * bps) else l
            pending[o++] = l
            pending[o++] = r
        }
        pendingPos = 0
        pendingLen = o
    }

    private fun sampleAt(buf: java.nio.ByteBuffer, base: Int, off: Int): Short {
        val p = base + off
        return when (encoding) {
            AudioFormat.ENCODING_PCM_8BIT -> (((buf.get(p).toInt() and 0xff) - 128) shl 8).toShort()
            AudioFormat.ENCODING_PCM_FLOAT -> (buf.getFloat(p).coerceIn(-1f, 1f) * 32767f).toInt().toShort()
            AudioFormat.ENCODING_PCM_32BIT -> (buf.getInt(p) shr 16).toShort()
            AudioFormat.ENCODING_PCM_24BIT_PACKED -> {
                // Little-endian 24-bit: keep the top two bytes.
                val hi = buf.get(p + 2).toInt()
                val mid = buf.get(p + 1).toInt() and 0xff
                ((hi shl 8) or mid).toShort()
            }
            else -> buf.getShort(p)
        }
    }

    override fun read(out: ShortArray): Int {
        if (closed) return 0
        var written = 0
        while (written < out.size) {
            if (pendingPos >= pendingLen) {
                if (outputDone) break
                pendingLen = 0
                pendingPos = 0
                step()
                continue
            }
            val n = min(out.size - written, pendingLen - pendingPos)
            System.arraycopy(pending, pendingPos, out, written, n)
            pendingPos += n
            written += n
        }
        return written
    }

    override fun close() {
        if (closed) return
        closed = true
        try { codec.stop() } catch (_: Exception) {}
        try { codec.release() } catch (_: Exception) {}
        try { extractor.release() } catch (_: Exception) {}
    }

    companion object {
        private const val TAG = "Lanefall"
        private const val MAX_RESTARTS = 3

        /** Longest song the analyser accepts. */
        const val MAX_ANALYSIS_SECONDS = 12 * 60

        /**
         * Decodes a whole file to mono 16-bit at the analysis rate.
         * Returns the samples and the file's real duration in seconds.
         */
        fun decodeForAnalysis(path: String, progress: (Float) -> Unit): Pair<ShortArray, Double> {
            DecoderStream(path).use { s ->
                if (s.durationSec > MAX_ANALYSIS_SECONDS) {
                    throw IOException("Songs longer than ${MAX_ANALYSIS_SECONDS / 60} minutes are not supported")
                }
                val resampler = MonoResampler(s.sampleRate, 2)
                val chunk = ShortArray(8192)
                val floats = FloatArray(8192)
                var frames = 0L
                while (true) {
                    val n = s.read(chunk)
                    if (n <= 0) break
                    for (i in 0 until n) floats[i] = chunk[i] / 32768f
                    resampler.push(floats, n / 2)
                    frames += n / 2
                    if (frames / s.sampleRate > MAX_ANALYSIS_SECONDS) {
                        throw IOException("Songs longer than ${MAX_ANALYSIS_SECONDS / 60} minutes are not supported")
                    }
                    if (s.durationSec > 0 && frames % (s.sampleRate * 5L) < n / 2) {
                        progress((frames.toDouble() / s.sampleRate / s.durationSec).toFloat().coerceIn(0f, 1f))
                    }
                }
                if (frames == 0L) throw IOException("The file decoded to no audio")
                return resampler.result() to frames.toDouble() / s.sampleRate
            }
        }
    }
}

/** PCM already in memory (used for the calibration click track). */
class MemoryReader(private val data: ShortArray, override val sampleRate: Int, startSec: Double) : PcmReader {
    private var pos = (max(0.0, startSec) * sampleRate).toInt() * 2
    override fun read(out: ShortArray): Int {
        val n = min(out.size, data.size - pos)
        if (n <= 0) return 0
        System.arraycopy(data, pos, out, 0, n)
        pos += n
        return n
    }
    override fun close() {}
}
