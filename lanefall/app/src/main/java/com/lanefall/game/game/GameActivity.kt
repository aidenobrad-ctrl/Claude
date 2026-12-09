package com.lanefall.game.game

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.lifecycleScope
import com.lanefall.game.LanefallApp
import com.lanefall.game.audio.AudioPlayer
import com.lanefall.game.audio.DecoderStream
import com.lanefall.game.core.Difficulty
import com.lanefall.game.core.EngineConfig
import com.lanefall.game.core.EngineState
import com.lanefall.game.core.GameEngine
import com.lanefall.game.core.GameStats
import com.lanefall.game.data.Library
import com.lanefall.game.ui.LanefallTheme
import com.lanefall.game.ui.Palette
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** One run of one song. Playlists chain runs by starting the next song's activity. */
class GameActivity : ComponentActivity(), GameView.Host {

    private sealed class Overlay {
        data object None : Overlay()
        data object Paused : Overlay()
        data class Revive(val left: Int) : Overlay()
        data class Results(val stats: GameStats, val newBest: Boolean, val failed: Boolean) : Overlay()
    }

    private var overlay by mutableStateOf<Overlay>(Overlay.None)
    private lateinit var engine: GameEngine
    private lateinit var player: AudioPlayer
    private lateinit var view: GameView
    private lateinit var queue: ArrayList<String>
    private var index = 0
    private lateinit var difficulty: Difficulty
    private var playlistName: String? = null
    private var reviveLimit = 3
    private var ended = false
    private var title = ""

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val repo = (application as LanefallApp).repo
        queue = intent.getStringArrayListExtra(EXTRA_QUEUE) ?: arrayListOf()
        index = intent.getIntExtra(EXTRA_INDEX, 0)
        difficulty = runCatching { Difficulty.valueOf(intent.getStringExtra(EXTRA_DIFFICULTY)!!) }.getOrDefault(Difficulty.NORMAL)
        playlistName = intent.getStringExtra(EXTRA_PLAYLIST)
        val song = queue.getOrNull(index)?.let { repo.library.value.song(it) }
        val charts = song?.let { repo.loadCharts(it.id) }
        val chart = charts?.charts?.get(difficulty)
        if (song == null || chart == null || chart.notes.isEmpty()) {
            Toast.makeText(this, "This song's level is missing. Try rebuilding it.", Toast.LENGTH_LONG).show()
            finish()
            return
        }
        title = song.title
        val settings = repo.settings.value
        reviveLimit = settings.reviveLimit
        engine = GameEngine(chart, EngineConfig(settings.strict, settings.endless, settings.speed.toDouble()))
        val file = repo.audioFile(song)
        player = AudioPlayer { start -> DecoderStream(file.path, start) }

        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= 28) {
            window.attributes = window.attributes.apply {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }
        preferHighRefreshRate()
        WindowCompat.setDecorFitsSystemWindows(window, false)

        view = GameView(this, engine, player, this).apply {
            offsetSec = settings.offsetMs / 1000.0
            showFps = settings.showFps
            haptics = settings.haptics
            endless = settings.endless
        }
        val compose = ComposeView(this).apply {
            setContent { LanefallTheme { OverlayUi() } }
        }
        val root = FrameLayout(this)
        root.addView(view, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        root.addView(compose, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        setContentView(root)
        WindowInsetsControllerCompat(window, root).apply {
            hide(WindowInsetsCompat.Type.systemBars())
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                when (overlay) {
                    Overlay.None -> view.act { e ->
                        if (e.state == EngineState.READY) runOnUiThread { finish() } else {
                            e.pause(player.songTime(System.nanoTime()) - view.offsetSec)
                            runOnUiThread { overlay = Overlay.Paused }
                        }
                    }
                    Overlay.Paused -> resumeGame()
                    else -> finish()
                }
            }
        })
        lifecycleScope.launch {
            while (true) {
                delay(500)
                player.lastError?.let {
                    Toast.makeText(this@GameActivity, "Audio problem: $it", Toast.LENGTH_LONG).show()
                    finish()
                    return@launch
                }
            }
        }
    }

    private fun preferHighRefreshRate() {
        val d = if (Build.VERSION.SDK_INT >= 30) display else @Suppress("DEPRECATION") windowManager.defaultDisplay
        d ?: return
        val cur = d.mode
        val best = d.supportedModes
            .filter { it.physicalWidth == cur.physicalWidth && it.physicalHeight == cur.physicalHeight }
            .maxByOrNull { it.refreshRate } ?: return
        window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
    }

    override fun onPause() {
        super.onPause()
        if (::view.isInitialized && overlay == Overlay.None && !ended) view.pauseFromOutside()
    }

    override fun onDestroy() {
        super.onDestroy()
        if (::player.isInitialized) player.release()
        if (::view.isInitialized) view.release()
    }

    // ------------------------------------------------------------------ host callbacks (UI thread)

    override fun onFailed() {
        view.act { e ->
            val used = e.revivesUsed
            runOnUiThread {
                val left = if (reviveLimit < 0) Int.MAX_VALUE else reviveLimit - used
                if (left > 0) overlay = Overlay.Revive(left) else lifecycleScope.launch { delay(900); endRun(failed = true) }
            }
        }
    }

    override fun onRoundCleared(round: Int) {
        if (!view.endless) endRun(failed = false)
    }

    override fun onPausedByPlayer() {
        if (!ended) overlay = Overlay.Paused
    }

    private fun resumeGame() {
        overlay = Overlay.None
        view.act { it.resume() }
    }

    private fun endRun(failed: Boolean) {
        if (ended) return
        ended = true
        val repo = (application as LanefallApp).repo
        val songId = queue[index]
        view.act { e ->
            e.finish()
            val stats = e.stats()
            runOnUiThread {
                val old = repo.library.value.best(songId, difficulty)
                val newBest = stats.score > (old?.score ?: 0)
                lifecycleScope.launch { repo.recordScore(songId, difficulty, stats) }
                overlay = Overlay.Results(stats, newBest, failed && !stats.cleared)
            }
        }
    }

    private fun startSong(i: Int) {
        startActivity(intent(this, queue, i, difficulty, playlistName))
        overridePendingTransitionCompat()
        finish()
    }

    @Suppress("DEPRECATION")
    private fun overridePendingTransitionCompat() {
        if (Build.VERSION.SDK_INT >= 34) overrideActivityTransition(OVERRIDE_TRANSITION_OPEN, 0, 0)
        else overridePendingTransition(0, 0)
    }

    // ------------------------------------------------------------------ overlays

    @Composable
    private fun OverlayUi() {
        when (val o = overlay) {
            Overlay.None -> Unit
            Overlay.Paused -> Panel("Paused") {
                BigButton("Resume") { resumeGame() }
                SmallButton("Restart") { startSong(index) }
                SmallButton(if (engineCleared()) "Finish run" else "Quit") {
                    if (engineCleared()) endRun(false) else finish()
                }
            }
            is Overlay.Revive -> Panel("Missed!") {
                Text(
                    if (o.left == Int.MAX_VALUE) "Revives: unlimited" else "Revives left: ${o.left}",
                    color = Palette.dim, fontSize = 15.sp,
                )
                Spacer(Modifier.height(4.dp))
                Text(
                    "Play resumes 2 seconds before the mistake after a 3-second countdown.",
                    color = Palette.dim, fontSize = 13.sp, textAlign = TextAlign.Center,
                )
                Spacer(Modifier.height(12.dp))
                BigButton("Revive") {
                    overlay = Overlay.None
                    view.act { it.revive() }
                }
                SmallButton("End run") { endRun(failed = true) }
            }
            is Overlay.Results -> ResultsPanel(o)
        }
    }

    private fun engineCleared(): Boolean = engine.roundsCleared >= 1

    @Composable
    private fun ResultsPanel(o: Overlay.Results) {
        val s = o.stats
        val hasNext = index + 1 < queue.size
        var auto by remember { mutableIntStateOf(if (hasNext) 6 else -1) }
        LaunchedEffect(hasNext) {
            if (!hasNext) return@LaunchedEffect
            while (auto > 0) { delay(1000); if (auto > 0) auto-- }
            if (auto == 0) startSong(index + 1)
        }
        Panel(if (s.cleared) "Cleared!" else "Run over") {
            Text(title, color = Palette.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
            Text("${difficulty.label}${playlistName?.let { " · $it (${index + 1}/${queue.size})" } ?: ""}", color = Palette.dim, fontSize = 13.sp)
            Spacer(Modifier.height(10.dp))
            Text(s.score.toString(), color = Palette.cyan, fontSize = 44.sp, fontWeight = FontWeight.Bold)
            if (o.newBest) Text("New best!", color = Palette.amber, fontWeight = FontWeight.Bold)
            Text("★".repeat(s.stars) + "☆".repeat(3 - s.stars) + if (s.crowns > 0) "   Crowns ${s.crowns}" else "", color = Palette.amber, fontSize = 22.sp)
            Spacer(Modifier.height(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Stat("Perfect", s.perfect); Stat("Great", s.great); Stat("Good", s.good)
            }
            Spacer(Modifier.height(4.dp))
            Text(
                "Accuracy ${"%.1f".format(s.accuracy * 100)}% · Max combo ${s.maxCombo} · Revives ${s.revivesUsed}",
                color = Palette.dim, fontSize = 12.sp, textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(14.dp))
            if (hasNext) {
                BigButton(if (auto > 0) "Next song ($auto)" else "Next song") { startSong(index + 1) }
                if (auto > 0) SmallButton("Stay here") { auto = -1 }
            }
            SmallButton("Play again") { startSong(index) }
            SmallButton(if (hasNext) "Stop playlist" else "Back") { finish() }
        }
    }

    @Composable
    private fun Stat(label: String, v: Int) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(v.toString(), color = Palette.text, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Text(label, color = Palette.dim, fontSize = 11.sp)
        }
    }

    @Composable
    private fun Panel(heading: String, content: @Composable () -> Unit) {
        Box(Modifier.fillMaxSize().background(Color(0xAA05061A)), contentAlignment = Alignment.Center) {
            Column(
                Modifier
                    .padding(28.dp)
                    .background(Palette.panel, RoundedCornerShape(24.dp))
                    .padding(horizontal = 24.dp, vertical = 22.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(heading, color = Palette.text, fontSize = 26.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(4.dp))
                content()
            }
        }
    }

    @Composable
    private fun BigButton(label: String, onClick: () -> Unit) {
        Button(
            onClick = onClick,
            modifier = Modifier.width(220.dp).height(52.dp),
            colors = ButtonDefaults.buttonColors(containerColor = Palette.cyan, contentColor = Color(0xFF00202A)),
            shape = RoundedCornerShape(16.dp),
        ) { Text(label, fontSize = 17.sp, fontWeight = FontWeight.Bold) }
    }

    @Composable
    private fun SmallButton(label: String, onClick: () -> Unit) {
        OutlinedButton(onClick = onClick, modifier = Modifier.width(220.dp), shape = RoundedCornerShape(16.dp)) {
            Text(label, color = Palette.text)
        }
    }

    companion object {
        private const val EXTRA_QUEUE = "queue"
        private const val EXTRA_INDEX = "index"
        private const val EXTRA_DIFFICULTY = "difficulty"
        private const val EXTRA_PLAYLIST = "playlist"

        fun intent(ctx: Context, queue: List<String>, index: Int, d: Difficulty, playlist: String? = null) =
            Intent(ctx, GameActivity::class.java)
                .putStringArrayListExtra(EXTRA_QUEUE, ArrayList(queue))
                .putExtra(EXTRA_INDEX, index)
                .putExtra(EXTRA_DIFFICULTY, d.name)
                .putExtra(EXTRA_PLAYLIST, playlist)

        @Suppress("unused")
        private fun scoreKey(id: String, d: Difficulty) = Library.scoreKey(id, d)
    }
}
