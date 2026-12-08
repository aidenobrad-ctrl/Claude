package com.lanefall.game.audio

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTimestamp
import android.media.AudioTrack
import android.os.Handler
import android.os.HandlerThread
import android.os.Process
import android.util.Log
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** Bytes in one 16-bit stereo frame. */
private const val FRAME_BYTES = 4

/**
 * AudioTrack buffer size for 16-bit stereo: twice the device minimum, at
 * least 1/8 s, rounded up to whole frames. AudioTrack rejects any size that
 * isn't a multiple of the frame size ("Invalid audio buffer size").
 */
fun trackBufferBytes(minBuf: Int, sampleRate: Int): Int {
    val want = max(if (minBuf > 0) minBuf * 2 else 0, sampleRate * FRAME_BYTES / 8)
    return max(FRAME_BYTES, (want + FRAME_BYTES - 1) / FRAME_BYTES * FRAME_BYTES)
}

/**
 * Plays a song through an AudioTrack and exposes a smooth song clock that
 * follows what the speaker is actually playing (via AudioTrack timestamps).
 *
 * [playFrom] may be given a negative time: the gap before 0 is played as
 * silence, so the clock runs through lead-ins and countdowns.
 */
class AudioPlayer(private val open: (startSec: Double) -> PcmReader) {
    private val ctl = HandlerThread("lanefall-audio-ctl", Process.THREAD_PRIORITY_AUDIO).apply { start() }
    private val handler = Handler(ctl.looper)

    private val lock = Any()
    @Volatile private var playing = false
    private var stoppedAt = 0.0
    private var anchorNanos = 0L
    private var anchorSong = 0.0
    private var haveTimestamp = false
    private var segStart = 0.0
    private var sampleRate = 44100
    private var track: AudioTrack? = null
    private var feeder: Feeder? = null
    private var generation = 0
    private val ts = AudioTimestamp()

    /** Error from the last start attempt, if any. */
    @Volatile var lastError: String? = null
        private set

    /** Current song time for a moment given in System.nanoTime() units. */
    fun songTime(nanos: Long): Double = synchronized(lock) {
        if (!playing) stoppedAt else anchorSong + (nanos - anchorNanos) / 1e9
    }

    val isPlaying: Boolean get() = playing

    /** Frames the audio device has played since the last start (for tests and diagnostics). */
    val framesPlayed: Long
        get() = synchronized(lock) { (track?.playbackHeadPosition ?: 0).toLong() and 0xffffffffL }

    /** Call once per frame: nudges the clock toward the audio hardware position. */
    fun sync(now: Long) {
        synchronized(lock) {
            val t = track ?: return
            if (!playing) return
            if (!t.getTimestamp(ts) || ts.framePosition <= 0) return
            val audio = segStart + ts.framePosition.toDouble() / sampleRate + (now - ts.nanoTime) / 1e9
            val predicted = anchorSong + (now - anchorNanos) / 1e9
            val err = audio - predicted
            if (!haveTimestamp || abs(err) > 0.05) {
                anchorNanos = now
                anchorSong = audio
                haveTimestamp = true
            } else {
                // Slew gently so the picture never jumps.
                anchorSong += err * 0.1
            }
        }
    }

    /** Starts playback from [songTime] seconds (asynchronously; the clock holds still until sound starts). */
    fun playFrom(songTime: Double) {
        val gen: Int
        synchronized(lock) {
            stopLocked()
            stoppedAt = songTime
            gen = ++generation
        }
        handler.post { startInternal(songTime, gen) }
    }

    fun stop() {
        synchronized(lock) {
            generation++
            stopLocked()
        }
    }

    private fun stopLocked() {
        if (playing) stoppedAt = anchorSong + (System.nanoTime() - anchorNanos) / 1e9
        playing = false
        haveTimestamp = false
        feeder?.halt()
        feeder = null
        // The feeder thread releases the track once its last write returns.
        track?.let { t -> try { t.pause(); t.flush() } catch (_: Exception) {} }
        track = null
    }

    private fun startInternal(songTime: Double, gen: Int) {
        val reader = try {
            open(max(0.0, songTime))
        } catch (e: Exception) {
            Log.e("Lanefall", "open audio", e)
            lastError = e.message ?: "Could not open the audio file"
            return
        }
        val sr = reader.sampleRate
        val minBuf = AudioTrack.getMinBufferSize(sr, AudioFormat.CHANNEL_OUT_STEREO, AudioFormat.ENCODING_PCM_16BIT)
        val t = try {
            buildTrack(sr, trackBufferBytes(minBuf, sr))
        } catch (e: Exception) {
            // Some devices refuse large buffers: fall back to the device's own minimum.
            Log.w("Lanefall", "AudioTrack with ${trackBufferBytes(minBuf, sr)} bytes failed; retrying", e)
            try {
                buildTrack(sr, trackBufferBytes(minBuf / 2, 0))
            } catch (e2: Exception) {
                Log.e("Lanefall", "AudioTrack", e2)
                reader.close()
                lastError = "This phone could not open an audio stream at $sr Hz (${e2.message ?: e2.javaClass.simpleName})"
                return
            }
        }
        val silenceFrames = if (songTime < 0) (-songTime * sr).toLong() else 0L
        val f = Feeder(t, reader, silenceFrames)
        // Prime the buffer so playback starts with real data.
        f.fill()
        synchronized(lock) {
            if (gen != generation) {
                f.halt(); reader.close(); t.release()
                return
            }
            sampleRate = sr
            segStart = songTime
            track = t
            feeder = f
            try { t.play() } catch (e: Exception) {
                lastError = e.message
                f.halt(); f.start()
                return
            }
            // Until the first hardware timestamp arrives, assume ~60 ms of output latency.
            anchorNanos = System.nanoTime() + 60_000_000L
            anchorSong = songTime
            haveTimestamp = false
            playing = true
            lastError = null
        }
        f.start()
    }

    private fun buildTrack(sr: Int, bytes: Int): AudioTrack =
        AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setSampleRate(sr)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .build(),
            )
            .setBufferSizeInBytes(bytes)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()

    fun release() {
        stop()
        handler.post { ctl.quitSafely() }
    }

    /** Pushes silence, then decoded audio, then endless silence into the track. Owns and releases both. */
    private class Feeder(val track: AudioTrack, val reader: PcmReader, var silenceFrames: Long) :
        Thread("lanefall-audio-feed") {
        @Volatile private var running = true
        private val buf = ShortArray(4096)
        private var ended = false

        fun halt() {
            running = false
            interrupt()
        }

        /** Writes one chunk synchronously (used before play()). */
        fun fill() {
            val n = produce()
            if (n > 0) track.write(buf, 0, n * 2)
        }

        private fun produce(): Int {
            val maxFrames = buf.size / 2
            if (silenceFrames > 0) {
                val n = min(maxFrames.toLong(), silenceFrames).toInt()
                java.util.Arrays.fill(buf, 0, n * 2, 0)
                silenceFrames -= n
                return n
            }
            if (!ended) {
                val got = try { reader.read(buf) } catch (_: Exception) { 0 }
                if (got > 0) return got / 2
                ended = true
            }
            java.util.Arrays.fill(buf, 0, buf.size, 0)
            return maxFrames
        }

        override fun run() {
            Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
            try {
                while (running) {
                    val n = produce()
                    var off = 0
                    while (off < n * 2 && running) {
                        val w = track.write(buf, off, n * 2 - off)
                        if (w <= 0) break
                        off += w
                    }
                }
            } catch (_: Exception) {
            } finally {
                try { reader.close() } catch (_: Exception) {}
                try { track.release() } catch (_: Exception) {}
            }
        }
    }
}
