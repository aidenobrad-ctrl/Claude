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
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.animateIntAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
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
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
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
import com.lanefall.game.ui.GhostButton
import com.lanefall.game.ui.GradientButton
import com.lanefall.game.ui.LanefallTheme
import com.lanefall.game.ui.Lf
import com.lanefall.game.ui.Palette
import com.lanefall.game.ui.Pill
import com.lanefall.game.ui.StarIcon
import com.lanefall.game.ui.diffColor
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
        val o = overlay
        AnimatedVisibility(o != Overlay.None, enter = fadeIn(tween(200)), exit = fadeOut(tween(150))) {
            Box(Modifier.fillMaxSize().background(Color(0xB305061A)))
        }
        when (o) {
            Overlay.None -> Unit
            Overlay.Paused -> Panel("Paused", Palette.brand) {
                BigButton("Resume", Icons.Default.PlayArrow) { resumeGame() }
                SmallButton("Restart") { startSong(index) }
                SmallButton(if (engineCleared()) "Finish run" else "Quit") {
                    if (engineCleared()) endRun(false) else finish()
                }
            }
            is Overlay.Revive -> Panel("Missed!", Palette.danger) {
                Pill(if (o.left == Int.MAX_VALUE) "Revives: unlimited" else "Revives left: ${o.left}", Palette.pink)
                Text(
                    "Play resumes 2 seconds before the mistake after a 3-second countdown.",
                    style = Lf.small, color = Palette.dim, textAlign = TextAlign.Center,
                    modifier = Modifier.padding(vertical = Lf.s),
                )
                BigButton("Revive", Icons.Default.Refresh) {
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
        // The score counts up and the stars land one by one.
        var shownStars by remember { mutableIntStateOf(0) }
        var target by remember { mutableIntStateOf(0) }
        LaunchedEffect(Unit) {
            target = s.score
            for (i in 1..s.stars) { delay(260); shownStars = i }
        }
        val score by animateIntAsState(target, tween(1100, easing = FastOutSlowInEasing), label = "score")
        Panel(if (s.cleared) "Cleared!" else "Run over", if (s.cleared) Palette.reward else Palette.danger) {
            Text(title, style = Lf.headline, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.padding(top = 4.dp)) {
                Pill(difficulty.label, diffColor(difficulty))
                playlistName?.let { Pill("$it · ${index + 1}/${queue.size}", Palette.dim) }
            }
            Spacer(Modifier.height(Lf.m))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for (i in 0 until 3) {
                    val on = i < shownStars
                    val sc by animateFloatAsState(if (on) 1f else 0.82f, spring(dampingRatio = 0.4f, stiffness = 300f), label = "star$i")
                    StarIcon(on, 38.dp, Modifier.scale(sc))
                }
            }
            if (s.crowns > 0) Text("♛ ${s.crowns} crown${if (s.crowns > 1) "s" else ""}", style = Lf.label, color = Palette.gold)
            Text(
                score.toString(),
                style = Lf.number.copy(fontSize = 52.sp, brush = Brush.linearGradient(listOf(Color.White, Palette.cyan))),
            )
            if (o.newBest) Pill("New best!", Palette.gold)
            Spacer(Modifier.height(Lf.m))
            JudgeBar("Perfect", s.perfect, s.perfect + s.great + s.good, Palette.gold)
            JudgeBar("Great", s.great, s.perfect + s.great + s.good, Palette.cyan)
            JudgeBar("Good", s.good, s.perfect + s.great + s.good, Palette.dim)
            Row(Modifier.fillMaxWidth().padding(top = Lf.m), horizontalArrangement = Arrangement.SpaceEvenly) {
                Stat("Accuracy", "${"%.1f".format(s.accuracy * 100)}%")
                Stat("Max combo", s.maxCombo.toString())
                Stat("Revives", s.revivesUsed.toString())
            }
            Spacer(Modifier.height(Lf.l))
            if (hasNext) {
                BigButton(if (auto > 0) "Next song ($auto)" else "Next song", Icons.Default.PlayArrow) { startSong(index + 1) }
                if (auto > 0) SmallButton("Stay here") { auto = -1 }
            }
            if (!hasNext) BigButton("Play again", Icons.Default.Refresh) { startSong(index) } else SmallButton("Play again") { startSong(index) }
            SmallButton(if (hasNext) "Stop playlist" else "Back") { finish() }
        }
    }

    @Composable
    private fun JudgeBar(label: String, v: Int, total: Int, color: Color) {
        val frac by animateFloatAsState(if (total > 0) v / total.toFloat() else 0f, tween(900, 200), label = "bar$label")
        Row(Modifier.width(260.dp).padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(label.uppercase(), style = Lf.overline, color = Palette.dim, modifier = Modifier.width(72.dp))
            Box(Modifier.weight(1f).height(8.dp).clip(CircleShape).background(Palette.card)) {
                Box(Modifier.fillMaxWidth(frac).fillMaxHeight().clip(CircleShape).background(color))
            }
            Text(v.toString(), style = Lf.number.copy(fontSize = 15.sp), color = color, textAlign = TextAlign.End, modifier = Modifier.width(48.dp))
        }
    }

    @Composable
    private fun Stat(label: String, v: String) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(v, style = Lf.number.copy(fontSize = 18.sp))
            Text(label.uppercase(), style = Lf.overline.copy(fontSize = 9.sp), color = Palette.faint)
        }
    }

    @Composable
    private fun Panel(heading: String, accent: Brush, content: @Composable () -> Unit) {
        var shown by remember { mutableStateOf(false) }
        LaunchedEffect(heading) { shown = true }
        val scale by animateFloatAsState(if (shown) 1f else 0.88f, spring(dampingRatio = 0.7f, stiffness = 400f), label = "panel")
        val alpha by animateFloatAsState(if (shown) 1f else 0f, tween(180), label = "panelAlpha")
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Column(
                Modifier
                    .padding(Lf.xl)
                    .scale(scale)
                    .alpha(alpha)
                    .clip(RoundedCornerShape(30.dp))
                    .background(Palette.panel)
                    .border(1.dp, Palette.stroke, RoundedCornerShape(30.dp))
                    .padding(horizontal = Lf.xl, vertical = Lf.xl),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Box(Modifier.width(44.dp).height(5.dp).clip(CircleShape).background(accent))
                Spacer(Modifier.height(Lf.s))
                Text(heading, style = Lf.display.copy(brush = accent))
                Spacer(Modifier.height(2.dp))
                content()
            }
        }
    }

    @Composable
    private fun BigButton(label: String, icon: ImageVector? = null, onClick: () -> Unit) {
        GradientButton(label, onClick, Modifier.width(240.dp), icon = icon, height = 54.dp)
    }

    @Composable
    private fun SmallButton(label: String, onClick: () -> Unit) {
        GhostButton(label, onClick, Modifier.width(240.dp), height = 46.dp)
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
