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

    private fun run(song: BuiltinSongs.Song, diff: Difficulty, shots: List<Double>, failAt: Double?) {
        val chart = BuiltinSongs.charts(song).charts[diff]!!
        val w = 1080; val h = 2340
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val r = Renderer(2.75f)
        r.setSize(w, h)
        val e = GameEngine(chart)
        e.listener = Quiet
        r.bind(e)
        val pressed = BooleanArray(4)
        val tag = "${song.id.removePrefix("builtin-")}-${diff.name.lowercase()}"
        fun frame(t: Double) {
            val pps = r.pps(e)
            e.tileTime = (r.tileH / pps).toDouble()
            e.touchPadTime = (r.laneW * 0.12f / pps).toDouble()
            r.draw(c, e, e.displayTime(t), t, 1f / 60, pressed, 60f, false)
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
                if (n.type == NoteType.SLIDE && n.slidePrev != null) {
                    e.pointerMove(slidePointers[n.spec.group]!!, n.lane, n.t)
                    held.entries.firstOrNull { it.key == slidePointers[n.spec.group] }?.setValue(n.lane)
                } else {
                    val p = pointer++
                    e.pointerDown(p, n.lane, n.t, n.t)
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
                if (rt <= t) { e.pointerUp(p, rt); held.remove(p); it.remove() }
            }
            pressed.fill(false)
            for (l in held.values) pressed[l] = true
            e.update(t)
            // Drawing is the slow part on a software emulator: only draw the
            // half second before each snapshot (enough for effects to settle).
            if (pending.isNotEmpty() && t >= pending[0] - 0.5) frame(t)
            if (pending.isNotEmpty() && t >= pending[0]) {
                save(bmp, "$tag-${"%.0f".format(pending[0] * 10)}")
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
        run(glass, Difficulty.EXPERT, listOf(12.0, 21.0), failAt = 24.0)
        run(glass, Difficulty.NORMAL, listOf(12.0, 21.0), failAt = 24.0)
    }
}
