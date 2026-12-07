package com.lanefall.game.gen

import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.tanh
import kotlin.random.Random

/** A small offline synthesizer for the built-in songs. Output: stereo float buffers. */
class Synth(val sampleRate: Int, seconds: Double) {
    val frames = (seconds * sampleRate).toInt()
    val left = FloatArray(frames)
    val right = FloatArray(frames)
    private val revL = FloatArray(frames)
    private val revR = FloatArray(frames)
    private val rng = Random(7)

    companion object {
        private const val TABLE = 4096
        private val SINE = FloatArray(TABLE + 1) { sin(2 * PI * it / TABLE).toFloat() }
        fun hz(midi: Double) = 440.0 * 2.0.pow((midi - 69) / 12.0)
    }

    private fun sinT(phase: Double): Float {
        val p = phase - kotlin.math.floor(phase)
        val x = p * TABLE
        val i = x.toInt()
        val f = (x - i).toFloat()
        return SINE[i] + (SINE[i + 1] - SINE[i]) * f
    }

    private fun add(i: Int, v: Float, pan: Float, send: Float) {
        if (i < 0 || i >= frames) return
        val l = v * (1f - max(0f, pan))
        val r = v * (1f + min(0f, pan))
        left[i] += l; right[i] += r
        if (send > 0f) { revL[i] += l * send; revR[i] += r * send }
    }

    /** Bell-like piano voice with a soft sustained layer so long notes keep sounding. */
    fun keys(start: Double, dur: Double, midi: Double, vel: Float, pan: Float = 0f, send: Float = 0.25f, pad: Float = 0.35f) {
        val f = hz(midi)
        val s0 = (start * sampleRate).toInt()
        val rel = 0.12
        val len = ((dur + rel + 0.6) * sampleRate).toInt()
        val harm = 6
        val amps = FloatArray(harm) { (1.0 / (it + 1.0).pow(1.35)).toFloat() }
        val env = DoubleArray(harm) { 1.0 }
        val mul = DoubleArray(harm) { exp(-(1.3 + 1.1 * it) / sampleRate) }
        val detune = 1.0015
        var e2 = 1.0
        val m2 = exp(-2.0 / sampleRate)
        var gate = 1.0
        val relMul = exp(-3.0 / (rel * sampleRate))
        for (n in 0 until len) {
            val t = n.toDouble() / sampleRate
            val att = min(1.0, t / 0.004)
            if (t >= dur) gate *= relMul
            var v = 0.0
            for (h in 0 until harm) {
                env[h] *= mul[h]
                if (env[h] < 1e-3) continue
                v += amps[h] * env[h] * sinT(f * (h + 1) * t)
            }
            e2 *= m2
            v += 0.25 * e2 * sinT(f * detune * t)
            val padEnv = min(1.0, t / 0.05) * gate * pad
            v += padEnv * (0.6 * sinT(f * t) + 0.18 * sinT(2 * f * t * 1.002))
            val out = (v * att * gate * vel * 0.32).toFloat()
            add(s0 + n, out, pan, send)
            if (gate < 1e-3) break
        }
    }

    /** Plucked synth (bright, short) for arpeggios. */
    fun pluck(start: Double, dur: Double, midi: Double, vel: Float, pan: Float = 0f, send: Float = 0.3f) {
        val f = hz(midi)
        val s0 = (start * sampleRate).toInt()
        val len = ((dur + 0.35) * sampleRate).toInt()
        for (n in 0 until len) {
            val t = n.toDouble() / sampleRate
            val att = min(1.0, t / 0.003)
            val bright = exp(-t * 9)
            var v = 0.0
            var a = 1.0
            for (h in 1..7) {
                v += a * sinT(f * h * t) * (if (h == 1) 1.0 else bright)
                a *= 0.62
            }
            val env = att * exp(-t * 4.5) * (if (t < dur) 1.0 else exp(-(t - dur) * 25))
            add(s0 + n, (v * env * vel * 0.16).toFloat(), pan, send)
        }
    }

    /** Warm pad chord voice. */
    fun pad(start: Double, dur: Double, midi: Double, vel: Float, pan: Float = 0f) {
        val f = hz(midi)
        val s0 = (start * sampleRate).toInt()
        val len = ((dur + 0.5) * sampleRate).toInt()
        for (n in 0 until len) {
            val t = n.toDouble() / sampleRate
            val env = min(1.0, t / 0.25) * (if (t < dur) 1.0 else exp(-(t - dur) / 0.5 * 3))
            val v = sinT(f * t) + 0.3 * sinT(f * 2.003 * t) + 0.12 * sinT(f * 3.0 * t) + 0.5 * sinT(f * 0.998 * t)
            add(s0 + n, (v * env * vel * 0.05).toFloat(), pan, 0.4f)
        }
    }

    fun bass(start: Double, dur: Double, midi: Double, vel: Float) {
        val f = hz(midi)
        val s0 = (start * sampleRate).toInt()
        val len = ((dur + 0.08) * sampleRate).toInt()
        for (n in 0 until len) {
            val t = n.toDouble() / sampleRate
            val env = min(1.0, t / 0.006) * exp(-t * 1.6) * (if (t < dur) 1.0 else exp(-(t - dur) * 40))
            val v = sinT(f * t) + 0.35 * sinT(2 * f * t) * exp(-t * 6) + 0.12 * sinT(3 * f * t) * exp(-t * 10)
            add(s0 + n, (v * env * vel * 0.34).toFloat(), 0f, 0f)
        }
    }

    fun kick(start: Double, vel: Float) {
        val s0 = (start * sampleRate).toInt()
        val len = (0.35 * sampleRate).toInt()
        var phase = 0.0
        for (n in 0 until len) {
            val t = n.toDouble() / sampleRate
            val f = 45 + 95 * exp(-t * 30)
            phase += f / sampleRate
            val v = sinT(phase) * exp(-t * 9) + (if (t < 0.004) (rng.nextFloat() - 0.5f) * 0.4f else 0f)
            add(s0 + n, (v * vel * 0.55).toFloat(), 0f, 0f)
        }
    }

    fun snare(start: Double, vel: Float, pan: Float = 0.05f) {
        val s0 = (start * sampleRate).toInt()
        val len = (0.22 * sampleRate).toInt()
        var lp = 0f
        for (n in 0 until len) {
            val t = n.toDouble() / sampleRate
            val noise = rng.nextFloat() * 2 - 1
            lp += 0.5f * (noise - lp)
            val hpNoise = noise - lp
            val v = hpNoise * exp(-t * 18) * 0.7 + sinT(185 * t) * exp(-t * 25) * 0.5
            add(s0 + n, (v * vel * 0.32).toFloat(), pan, 0.15f)
        }
    }

    fun hat(start: Double, vel: Float, open: Boolean = false, pan: Float = 0.25f) {
        val s0 = (start * sampleRate).toInt()
        val decay = if (open) 9.0 else 45.0
        val len = ((if (open) 0.35 else 0.08) * sampleRate).toInt()
        var lp = 0f
        for (n in 0 until len) {
            val t = n.toDouble() / sampleRate
            val noise = rng.nextFloat() * 2 - 1
            lp += 0.6f * (noise - lp)
            val v = (noise - lp) * exp(-t * decay)
            add(s0 + n, (v * vel * 0.13).toFloat(), pan, 0.05f)
        }
    }

    /** Adds a light Schroeder reverb from the send buffers and soft-limits the mix. */
    fun finish(): ShortArray {
        reverb(revL, left, 0)
        reverb(revR, right, 23)
        var peak = 1e-6f
        for (i in 0 until frames) peak = max(peak, max(kotlin.math.abs(left[i]), kotlin.math.abs(right[i])))
        val gain = 0.9f / max(0.6f, peak)
        val out = ShortArray(frames * 2)
        for (i in 0 until frames) {
            val l = tanh((left[i] * gain).toDouble()).toFloat()
            val r = tanh((right[i] * gain).toDouble()).toFloat()
            out[2 * i] = (l * 32000).toInt().toShort()
            out[2 * i + 1] = (r * 32000).toInt().toShort()
        }
        return out
    }

    private fun reverb(input: FloatArray, out: FloatArray, spread: Int) {
        val scale = sampleRate / 44100.0
        val combLens = intArrayOf(1116, 1188, 1277, 1356).map { ((it + spread) * scale).toInt() }
        val apLens = intArrayOf(556, 441).map { ((it + spread) * scale).toInt() }
        val combs = combLens.map { FloatArray(it) }
        val combIdx = IntArray(4)
        val combLp = FloatArray(4)
        val aps = apLens.map { FloatArray(it) }
        val apIdx = IntArray(2)
        val fb = 0.8f
        val damp = 0.3f
        for (i in 0 until frames) {
            val x = input[i] * 0.3f
            var s = 0f
            for (c in 0 until 4) {
                val buf = combs[c]
                val y = buf[combIdx[c]]
                combLp[c] = y * (1 - damp) + combLp[c] * damp
                buf[combIdx[c]] = x + combLp[c] * fb
                combIdx[c] = (combIdx[c] + 1) % buf.size
                s += y
            }
            for (a in 0 until 2) {
                val buf = aps[a]
                val b = buf[apIdx[a]]
                val y = -s + b
                buf[apIdx[a]] = s + b * 0.5f
                apIdx[a] = (apIdx[a] + 1) % buf.size
                s = y
            }
            out[i] += s * 0.5f
        }
    }
}
