package com.lanefall.game

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.lanefall.game.core.Difficulty
import com.lanefall.game.core.EngineListener
import com.lanefall.game.core.EngineState
import com.lanefall.game.core.GameEngine
import com.lanefall.game.core.NoteType
import com.lanefall.game.game.Fingers
import com.lanefall.game.game.Renderer
import com.lanefall.game.gen.BuiltinSongs
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Draws game frames with the real renderer and Android's own graphics into
 * PNG files (files/snap-*.png), so the board can be checked even when an
 * emulator's display is unreliable. A simulated player hits every tile, then
 * one run is left to fail.
 */
@RunWith(AndroidJUnit4::class)
class BoardSnapshotTest {
    private val out = InstrumentationRegistry.getInstrumentation().targetContext.filesDir
    private object Quiet : EngineListener

    private fun save(bmp: Bitmap, name: String) {
        File(out, "snap-$name.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private fun run(song: BuiltinSongs.Song, diff: Difficulty, failAt: Double?) {
        val chart = BuiltinSongs.charts(song).charts[diff]!!
        // Two thirds of a 1080x2340 phone: software drawing on the emulator is slow.
        val w = 720; val h = 1560
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val r = Renderer(1.83f)
        r.setSize(w, h)
        val e = GameEngine(chart)
        e.listener = Quiet
        r.bind(e)
        val fingers = Fingers()
        // Moments worth seeing: mid-slide, mid-hold, just after the 25th hit, mid-song.
        val sorted = e.notes.sortedBy { it.t }
        val slideMid = sorted.firstOrNull { it.type == NoteType.SLIDE && it.spec.seg == 2 && (failAt == null || it.t < failAt) }?.t
        val holdMid = sorted.firstOrNull { it.type == NoteType.HOLD && it.end - it.t > 0.6 && (failAt == null || it.t < failAt) }?.let { it.t + 0.45 * (it.end - it.t) }
        val combo = sorted.getOrNull(24)?.t?.plus(0.3)
        val shots = listOfNotNull(slideMid?.plus(0.02), holdMid, combo, 12.0).filter { failAt == null || it < failAt - 0.3 }.distinct()
        val names = HashMap<Double, String>()
        slideMid?.let { names[it + 0.02] = "slide" }
        holdMid?.let { names[it] = "hold" }
        combo?.let { names[it] = "combo25" }
        names[12.0] = "120"
        val pressed = BooleanArray(4)
        val tag = "${song.id.removePrefix("builtin-")}-${diff.name.lowercase()}"
        fun frame(t: Double) {
            val pps = r.pps(e)
            e.tileTime = (r.tileH / pps).toDouble()
            e.touchPadTime = (r.laneW * 0.12f / pps).toDouble()
            fingers.markSliding(e)
            r.draw(c, e, e.displayTime(t), t, 1f / 60, pressed, 60f, false, fingers)
        }
        frame(0.0)
        save(bmp, "$tag-ready")
        e.pointerDown(0, e.startLane, e.startTime, e.startTime)
        val byTime = e.notes.sortedBy { it.t }
        val releases = ArrayList<Pair<Double, Int>>()
        val slidePointers = HashMap<Int, Int>()
        val held = HashMap<Int, Int>()
        var t = e.startTime
        var idx = 0
        var pointer = 10
        val pending = shots.sorted().toMutableList()
        while (e.state == EngineState.PLAYING && t < chart.duration + 5) {
            val playing = failAt == null || t < failAt
            while (playing && idx < byTime.size && byTime[idx].t <= t) {
                val n = byTime[idx]
                val fy = r.hitY - r.tileH * 0.35f
                if (n.type == NoteType.SLIDE && n.slidePrev != null) {
                    val sp = slidePointers[n.spec.group]!!
                    e.pointerMove(sp, n.lane, n.t)
                    fingers.move(sp, (n.lane + 0.5f) * r.laneW, fy)
                    held.entries.firstOrNull { it.key == sp }?.setValue(n.lane)
                } else {
                    val p = pointer++
                    e.pointerDown(p, n.lane, n.t, n.t)
                    fingers.down(p, (n.lane + 0.5f) * r.laneW, fy)
                    held[p] = n.lane
                    when (n.type) {
                        NoteType.HOLD -> releases.add(n.end to p)
                        NoteType.SLIDE -> { slidePointers[n.spec.group] = p; releases.add(n.t + 0.6 to p) }
                        else -> releases.add(n.t + 0.08 to p)
                    }
                }
                idx++
            }
            val it = releases.iterator()
            while (it.hasNext()) {
                val (rt, p) = it.next()
                if (rt <= t) { e.pointerUp(p, rt); fingers.up(p); held.remove(p); it.remove() }
            }
            pressed.fill(false)
            for (l in held.values) pressed[l] = true
            e.update(t)
            // Drawing is the slow part on a software emulator: only draw the
            // half second before each snapshot (enough for effects to settle).
            if (pending.isNotEmpty() && t >= pending[0] - 0.4) frame(t)
            if (pending.isNotEmpty() && t >= pending[0]) {
                save(bmp, "$tag-${names[pending[0]] ?: "%.0f".format(pending[0] * 10)}")
                pending.removeAt(0)
            }
            t += 1.0 / 60
        }
        if (failAt != null) {
            assertEquals(EngineState.FAILED, e.state)
            repeat(30) { frame(t); t += 1.0 / 60 }
            save(bmp, "$tag-missed")
        }
    }

    @Test
    fun drawBoards() {
        val glass = BuiltinSongs.songs[0]
        run(glass, Difficulty.NORMAL, failAt = 26.0)
        run(BuiltinSongs.songs[1], Difficulty.HARD, failAt = null)
    }
}
