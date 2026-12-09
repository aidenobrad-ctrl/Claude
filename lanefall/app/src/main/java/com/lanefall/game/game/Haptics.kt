package com.lanefall.game.game

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import com.lanefall.game.core.FxEvent
import com.lanefall.game.core.Judgement

/**
 * The game's vibrations. Each kind of moment has its own feel: a crisp click
 * for a Perfect, a lighter tick for other hits and each slide tile, a rising
 * buzz for a finished slide, soft pulses while holding, a double knock for
 * combo milestones and a heavy thud for a mistake.
 *
 * Effects are built once for the best the phone supports (composed
 * primitives on Android 11+, predefined effects on 10, simple pulses before)
 * and played from a background thread so the render thread never waits.
 */
class Haptics(context: Context) {
    private val vibrator: Vibrator? = try {
        if (Build.VERSION.SDK_INT >= 31) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            context.getSystemService(Vibrator::class.java)
        }
    } catch (_: Exception) {
        null
    }
    private val usable = vibrator?.hasVibrator() == true
    private val amplitude = usable && vibrator!!.hasAmplitudeControl()
    private val thread = HandlerThread("lanefall-haptics").apply { start() }
    private val handler = Handler(thread.looper)

    @Volatile var enabled = true

    /** Last time a light effect played, to keep fast streams of hits crisp. */
    private var lastLight = 0L

    private inner class Fx(val effect: VibrationEffect?, val strong: Boolean) : Runnable {
        override fun run() {
            val v = vibrator ?: return
            val e = effect ?: return
            try {
                if (Build.VERSION.SDK_INT >= 33) {
                    v.vibrate(e, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_MEDIA))
                } else {
                    @Suppress("DEPRECATION")
                    v.vibrate(e, gameAudio)
                }
            } catch (_: Exception) {
            }
        }
    }

    private val gameAudio = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).build()

    // ------------------------------------------------------------------ effects

    private val perfect = Fx(build(prims(P_CLICK to 0.85f), predef(EFFECT_CLICK), pulse(14, 210)), false)
    private val hit = Fx(build(prims(P_TICK to 0.75f), predef(EFFECT_TICK), pulse(10, 130)), false)
    private val slideStep = Fx(build(prims(P_TICK to 0.55f), predef(EFFECT_TICK), pulse(8, 100)), false)
    private val holdTick = Fx(build(prims(lowTick() to 0.5f), predef(EFFECT_TICK), pulse(6, 70)), false)
    private val countdown = Fx(build(prims(P_TICK to 0.9f), predef(EFFECT_TICK), pulse(10, 150)), false)
    private val go = Fx(build(prims(P_CLICK to 1f), predef(EFFECT_CLICK), pulse(18, 230)), true)
    private val holdDone = Fx(build(prims(P_CLICK to 1f), predef(EFFECT_HEAVY_CLICK), pulse(20, 255)), true)
    private val slideDone = Fx(
        build(prims(P_QUICK_RISE to 0.7f, P_CLICK to 1f), predef(EFFECT_DOUBLE_CLICK), wave(longArrayOf(0, 14, 40, 22), intArrayOf(0, 150, 0, 255))),
        true,
    )
    private val combo = Fx(
        build(prims(P_CLICK to 0.8f, P_CLICK to 1f), predef(EFFECT_DOUBLE_CLICK), wave(longArrayOf(0, 16, 60, 22), intArrayOf(0, 200, 0, 255))),
        true,
    )
    private val star = Fx(
        build(prims(P_QUICK_RISE to 0.9f, P_CLICK to 1f), predef(EFFECT_DOUBLE_CLICK), wave(longArrayOf(0, 25, 30, 20), intArrayOf(0, 120, 0, 255))),
        true,
    )
    private val fail = Fx(
        build(prims(thud() to 1f, P_CLICK to 0.7f), predef(EFFECT_HEAVY_CLICK), wave(longArrayOf(0, 45, 60, 70), intArrayOf(0, 255, 0, 160))),
        true,
    )
    private val roundClear = Fx(
        build(prims(P_SLOW_RISE to 0.7f, P_CLICK to 1f, P_CLICK to 0.8f), predef(EFFECT_DOUBLE_CLICK), wave(longArrayOf(0, 60, 50, 20, 70, 20), intArrayOf(0, 90, 0, 255, 0, 220))),
        true,
    )

    // ------------------------------------------------------------------ game events

    /** Plays the vibration for one engine event (called on the render thread). */
    fun onFx(f: FxEvent) {
        when (f.kind) {
            FxEvent.HIT -> when {
                f.note?.dragged == true -> play(slideStep)
                f.judgement == Judgement.PERFECT -> play(perfect)
                else -> play(hit)
            }
            FxEvent.HOLD_TICK -> play(holdTick)
            FxEvent.HOLD_DONE -> play(holdDone)
            FxEvent.SLIDE_DONE -> play(slideDone)
            FxEvent.COMBO -> play(combo)
            FxEvent.STAR -> play(star)
            FxEvent.ROUND -> play(roundClear)
            FxEvent.FAIL_MISS, FxEvent.FAIL_TAP -> play(fail)
        }
    }

    fun countdownTick() = play(countdown)
    fun countdownGo() = play(go)

    private fun play(f: Fx) {
        if (!enabled || !usable || f.effect == null) return
        if (!f.strong) {
            // Two hits in the same instant (a double) feel like one.
            val now = SystemClock.uptimeMillis()
            if (now - lastLight < 28) return
            lastLight = now
        } else {
            handler.removeCallbacksAndMessages(null)
        }
        handler.post(f)
    }

    fun release() {
        handler.removeCallbacksAndMessages(null)
        thread.quitSafely()
    }

    // ------------------------------------------------------------------ building

    /** The best of the three forms the phone can play. */
    private fun build(primitive: VibrationEffect?, predefined: VibrationEffect?, simple: VibrationEffect?): VibrationEffect? =
        if (!usable) null else primitive ?: predefined ?: simple

    private fun prims(vararg parts: Pair<Int, Float>): VibrationEffect? {
        if (!usable || Build.VERSION.SDK_INT < 30) return null
        return try {
            val ids = parts.map { it.first }.toIntArray()
            if (!vibrator!!.areAllPrimitivesSupported(*ids)) return null
            val c = VibrationEffect.startComposition()
            parts.forEachIndexed { i, (id, scale) -> c.addPrimitive(id, scale, if (i == 0) 0 else 24) }
            c.compose()
        } catch (_: Exception) {
            null
        }
    }

    private fun predef(id: Int): VibrationEffect? {
        if (!usable || Build.VERSION.SDK_INT < 29) return null
        return try { VibrationEffect.createPredefined(id) } catch (_: Exception) { null }
    }

    private fun pulse(ms: Long, amp: Int): VibrationEffect? {
        if (!usable) return null
        return try {
            VibrationEffect.createOneShot(ms, if (amplitude) amp else VibrationEffect.DEFAULT_AMPLITUDE)
        } catch (_: Exception) {
            null
        }
    }

    private fun wave(timings: LongArray, amps: IntArray): VibrationEffect? {
        if (!usable) return null
        return try {
            if (amplitude) VibrationEffect.createWaveform(timings, amps, -1)
            else VibrationEffect.createWaveform(timings, -1)
        } catch (_: Exception) {
            null
        }
    }

    private fun lowTick(): Int = if (Build.VERSION.SDK_INT >= 31) VibrationEffect.Composition.PRIMITIVE_LOW_TICK else P_TICK
    private fun thud(): Int = if (Build.VERSION.SDK_INT >= 31) VibrationEffect.Composition.PRIMITIVE_THUD else P_CLICK

    private companion object {
        // Primitive and predefined ids (fixed values in the Android API).
        const val P_CLICK = 1
        const val P_QUICK_RISE = 4
        const val P_SLOW_RISE = 5
        const val P_TICK = 7
        const val EFFECT_CLICK = 0
        const val EFFECT_DOUBLE_CLICK = 1
        const val EFFECT_TICK = 2
        const val EFFECT_HEAVY_CLICK = 5
    }
}
