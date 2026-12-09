package com.lanefall.game.game

import android.annotation.SuppressLint
import android.content.Context
import android.os.Build
import android.os.HandlerThread
import android.os.Process
import android.util.Log
import android.view.Choreographer
import android.view.MotionEvent
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import com.lanefall.game.audio.AudioPlayer
import com.lanefall.game.core.EngineListener
import com.lanefall.game.core.EngineState
import com.lanefall.game.core.GameEngine
import com.lanefall.game.core.LANES
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.math.ceil
import kotlin.math.min

/**
 * Draws the board on its own thread, timed by Choreographer (vsync), and feeds
 * touches to the engine with their hardware timestamps so judgements do not
 * depend on when a frame happens to run.
 */
@SuppressLint("ViewConstructor")
class GameView(
    context: Context,
    private val engine: GameEngine,
    private val player: AudioPlayer,
    private val host: Host,
) : SurfaceView(context), SurfaceHolder.Callback {

    interface Host {
        /** Called on the UI thread when the engine needs the player's attention. */
        fun onFailed()
        fun onRoundCleared(round: Int)
        fun onPausedByPlayer()
    }

    @Volatile var offsetSec = 0.0
    @Volatile var showFps = false
    @Volatile var haptics = true
        set(v) { field = v; buzz.enabled = v }
    @Volatile var endless = true

    private val buzz = Haptics(context)
    private val fingers = Fingers()
    private var lastCountdown = 0

    private val renderer = Renderer(resources.displayMetrics.density)
    private val inputs = ConcurrentLinkedQueue<Input>()
    private val actions = ConcurrentLinkedQueue<(GameEngine) -> Unit>()
    private var thread: RenderThread? = null
    @Volatile private var sizeW = 0
    @Volatile private var sizeH = 0

    // Render-thread state.
    private val pointerLane = HashMap<Int, Int>()
    private val pressed = BooleanArray(LANES)
    private var lastFrameNanos = 0L
    private var fps = 60f
    private var failSince = 0L
    private var nextRoundAt = 0L
    private var lastState = EngineState.READY

    private class Input(val kind: Int, val id: Int, val x: Float, val y: Float, val nanos: Long)

    init {
        holder.addCallback(this)
        isFocusable = true
        renderer.bind(engine)
        engine.listener = object : EngineListener {
            override fun playFrom(songTime: Double) = player.playFrom(songTime + offsetSec)
            override fun stopAudio() = player.stop()
            override fun onFail() {
                failSince = System.nanoTime()
                post { host.onFailed() }
            }
            override fun onRoundClear(round: Int) {
                if (endless) {
                    nextRoundAt = System.nanoTime() + 1_300_000_000L
                }
                post { host.onRoundCleared(round) }
            }
        }
    }

    /** Runs [f] on the render thread before the next frame. */
    fun act(f: (GameEngine) -> Unit) {
        actions.add(f)
    }

    /** Game time now (audio clock minus the player's offset). */
    private fun gameTime(nanos: Long) = player.songTime(nanos) - offsetSec

    // ------------------------------------------------------------------ input

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(ev: MotionEvent): Boolean {
        val nanos = if (Build.VERSION.SDK_INT >= 34) ev.eventTimeNanos else ev.eventTime * 1_000_000L
        when (ev.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                val i = ev.actionIndex
                inputs.add(Input(DOWN, ev.getPointerId(i), ev.getX(i), ev.getY(i), nanos))
                if (ev.actionMasked == MotionEvent.ACTION_DOWN && Build.VERSION.SDK_INT >= 30) {
                    requestUnbufferedDispatch(ev)
                }
            }
            MotionEvent.ACTION_MOVE -> {
                for (i in 0 until ev.pointerCount) inputs.add(Input(MOVE, ev.getPointerId(i), ev.getX(i), ev.getY(i), nanos))
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> {
                val i = ev.actionIndex
                inputs.add(Input(UP, ev.getPointerId(i), ev.getX(i), ev.getY(i), nanos))
            }
            MotionEvent.ACTION_CANCEL -> {
                for (i in 0 until ev.pointerCount) inputs.add(Input(UP, ev.getPointerId(i), ev.getX(i), ev.getY(i), nanos))
            }
        }
        return true
    }

    private fun laneOf(x: Float) = (x / renderer.laneW).toInt().coerceIn(0, LANES - 1)

    /** Releases the vibration thread; call when the activity is destroyed. */
    fun release() = buzz.release()

    private fun processInputs() {
        while (true) {
            val ev = inputs.poll() ?: break
            val t = gameTime(ev.nanos)
            when (ev.kind) {
                DOWN -> {
                    // The pause button is only shown (and only takes taps) once the song has started.
                    if (renderer.pauseRect.contains(ev.x, ev.y) &&
                        (engine.state == EngineState.PLAYING || engine.state == EngineState.COUNTDOWN)
                    ) {
                        pauseNow()
                        continue
                    }
                    val lane = laneOf(ev.x)
                    pointerLane[ev.id] = lane
                    val disp = engine.displayTime(t)
                    val touchT = disp + (renderer.hitY - ev.y) / renderer.pps(engine)
                    engine.pointerDown(ev.id, lane, t, touchT, (ev.x / renderer.laneW).toDouble())
                    fingers.down(ev.id, ev.x, ev.y)
                }
                MOVE -> {
                    if (!pointerLane.containsKey(ev.id)) continue
                    fingers.move(ev.id, ev.x, ev.y)
                    val lane = laneOf(ev.x)
                    if (pointerLane[ev.id] != lane) {
                        pointerLane[ev.id] = lane
                        engine.pointerMove(ev.id, lane, t)
                    }
                }
                UP -> {
                    pointerLane.remove(ev.id)
                    engine.pointerUp(ev.id, t)
                    fingers.up(ev.id)
                }
            }
        }
        pressed.fill(false)
        for (l in pointerLane.values) pressed[l] = true
        fingers.markSliding(engine)
    }

    private fun pauseNow() {
        if (engine.state != EngineState.PLAYING && engine.state != EngineState.COUNTDOWN) return
        engine.pause(gameTime(System.nanoTime()))
        pointerLane.clear()
        fingers.clear()
        post { host.onPausedByPlayer() }
    }

    /** Pauses from outside (app sent to background); waits briefly for the render thread. */
    fun pauseFromOutside() {
        val th = thread
        if (th != null && th.isAlive) {
            val latch = CountDownLatch(1)
            act { pauseNow(); latch.countDown() }
            if (!latch.await(250, TimeUnit.MILLISECONDS)) player.stop()
        } else {
            pauseNow()
        }
        player.stop()
    }

    // ------------------------------------------------------------------ frame

    private fun frame() {
        val now = System.nanoTime()
        val dt = if (lastFrameNanos == 0L) 1f / 60 else ((now - lastFrameNanos) / 1e9f).coerceIn(0.001f, 0.1f)
        lastFrameNanos = now
        fps = fps * 0.92f + (1f / dt) * 0.08f

        player.sync(now)
        while (true) {
            val a = actions.poll() ?: break
            a(engine)
        }
        if (sizeW != renderer.width || sizeH != renderer.height) {
            if (sizeW > 0 && sizeH > 0) renderer.setSize(sizeW, sizeH)
        }
        val pps = renderer.pps(engine)
        engine.tileTime = (renderer.tileH / pps).toDouble()
        engine.touchPadTime = (renderer.laneW * 0.12f / pps).toDouble()
        processInputs()

        val t = gameTime(now)
        engine.update(t)
        if (nextRoundAt != 0L && now >= nextRoundAt) {
            nextRoundAt = 0L
            if (engine.state == EngineState.ROUND_CLEAR) engine.nextRound()
        }
        if (engine.state != lastState) {
            if (engine.state != EngineState.PLAYING) { pointerLane.clear(); fingers.clear() }
            lastState = engine.state
        }
        // Vibrations for this frame's hits, slides, combos and mistakes.
        if (haptics) {
            val fx = engine.fx
            for (i in 0 until fx.size) buzz.onFx(fx[i])
            val cd = ceil(engine.countdownLeft(t)).toInt()
            if (cd != lastCountdown) {
                if (cd in 1..3) buzz.countdownTick() else if (cd == 0 && engine.state == EngineState.PLAYING) buzz.countdownGo()
                lastCountdown = cd
            }
        }

        // Draw slightly ahead to make up for the time a frame takes to reach the screen.
        val lead = if (engine.state == EngineState.PLAYING) (1.5f * min(dt, 1f / 30)).toDouble() else 0.0
        var disp = engine.displayTime(t + lead)
        if (engine.state == EngineState.FAILED) {
            // Scroll back to show the tile that was missed.
            val k = min(1.0, (now - failSince) / 350_000_000.0)
            val ease = 1 - (1 - k) * (1 - k)
            disp = engine.failTime + (engine.failShowTime - engine.failTime) * ease
        }

        val canvas = try { holder.lockHardwareCanvas() } catch (e: Exception) { null } ?: return
        try {
            renderer.draw(canvas, engine, disp, t, dt, pressed, fps, showFps, fingers)
        } catch (e: Exception) {
            Log.e("Lanefall", "draw", e)
        } finally {
            try { holder.unlockCanvasAndPost(canvas) } catch (_: Exception) {}
        }
    }

    // ------------------------------------------------------------------ surface

    override fun surfaceCreated(holder: SurfaceHolder) {
        if (Build.VERSION.SDK_INT >= 30) {
            val rate = display?.mode?.refreshRate ?: 60f
            try { holder.surface.setFrameRate(rate, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT) } catch (_: Exception) {}
        }
        thread = RenderThread().also { it.start() }
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
        sizeW = width
        sizeH = height
    }

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        thread?.shutdown()
        thread = null
    }

    private inner class RenderThread : HandlerThread("lanefall-render", Process.THREAD_PRIORITY_DISPLAY), Choreographer.FrameCallback {
        @Volatile private var running = true
        private var choreographer: Choreographer? = null

        override fun onLooperPrepared() {
            choreographer = Choreographer.getInstance()
            choreographer?.postFrameCallback(this)
        }

        override fun doFrame(frameTimeNanos: Long) {
            if (!running) return
            frame()
            if (running) choreographer?.postFrameCallback(this)
        }

        fun shutdown() {
            val done = CountDownLatch(1)
            val h = android.os.Handler(looper)
            h.post {
                running = false
                choreographer?.removeFrameCallback(this)
                done.countDown()
            }
            done.await(500, TimeUnit.MILLISECONDS)
            quitSafely()
            try { join(500) } catch (_: InterruptedException) {}
        }
    }

    companion object {
        private const val DOWN = 0
        private const val MOVE = 1
        private const val UP = 2
    }
}
