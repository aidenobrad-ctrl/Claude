package com.lanefall.game.ui

import android.annotation.SuppressLint
import android.os.Build
import android.view.MotionEvent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInteropFilter
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.lanefall.game.BuildConfig
import com.lanefall.game.audio.AudioPlayer
import com.lanefall.game.audio.MemoryReader
import com.lanefall.game.data.Repository
import com.lanefall.game.data.Settings
import com.lanefall.game.gen.Calibration
import kotlinx.coroutines.delay
import kotlin.math.roundToInt

@Composable
fun SettingsScreen(repo: Repository, s: Settings, onCalibrate: () -> Unit) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Lf.l),
    ) {
        ScreenHeader("Settings", subtitle = "Everything is saved on this phone", overline = "Preferences")

        SectionTitle("Timing")
        Group {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Audio offset", style = Lf.headline)
                    Text("Raise it if tiles reach the line before you hear the note.", style = Lf.small, color = Palette.dim)
                }
                Spacer(Modifier.width(Lf.m))
                ValueBadge("${if (s.offsetMs > 0) "+" else ""}${s.offsetMs} ms")
            }
            Slider(
                value = s.offsetMs.toFloat(),
                onValueChange = { v -> repo.updateSettings { it.copy(offsetMs = (v / 5).roundToInt() * 5) } },
                valueRange = -250f..250f,
                colors = lfSliderColors(),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(Lf.s)) {
                GradientButton("Calibrate by tapping", onCalibrate, Modifier.weight(1f), icon = LfIcons.Gauge, height = 46.dp)
                GhostButton("Reset", { repo.updateSettings { it.copy(offsetMs = 0) } }, height = 46.dp)
            }
        }

        SectionTitle("Revives")
        Group {
            Text("Revives per run", style = Lf.headline)
            Text("After a miss, carry on from 2 seconds before it after a 3-second countdown. Free, no ads.", style = Lf.small, color = Palette.dim)
            Spacer(Modifier.height(Lf.m))
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                for (v in listOf(0, 1, 2, 3, 5, 10, -1)) {
                    GlassChip(if (v < 0) "∞" else v.toString(), s.reviveLimit == v, Palette.cyan, { repo.updateSettings { it.copy(reviveLimit = v) } }, Modifier.weight(1f))
                }
            }
        }

        SectionTitle("Gameplay")
        Group {
            Toggle("Strict taps", "Tapping an empty lane ends the run, like the classic game. Taps just beside a tile always count.", s.strict) { v -> repo.updateSettings { it.copy(strict = v) } }
            Hairline(Modifier.padding(vertical = Lf.s))
            Toggle("Endless rounds", "After you clear a song it repeats faster; each extra round earns a crown (up to 3).", s.endless) { v -> repo.updateSettings { it.copy(endless = v) } }
            Hairline(Modifier.padding(vertical = Lf.s))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Scroll speed", style = Lf.headline)
                    Text("On top of each difficulty's own speed.", style = Lf.small, color = Palette.dim)
                }
                ValueBadge("×${"%.2f".format(s.speed)}")
            }
            Slider(
                value = s.speed,
                onValueChange = { v -> repo.updateSettings { it.copy(speed = (v * 20).roundToInt() / 20f) } },
                valueRange = 0.7f..1.6f,
                colors = lfSliderColors(),
            )
        }

        SectionTitle("Feel")
        Group {
            Toggle("Vibration", "A click for each hit, pulses while holding, a buzz for finished slides and combos, a thud for a mistake.", s.haptics) { v -> repo.updateSettings { it.copy(haptics = v) } }
            Hairline(Modifier.padding(vertical = Lf.s))
            Toggle("Show frame rate", null, s.showFps) { v -> repo.updateSettings { it.copy(showFps = v) } }
        }

        SectionTitle("Scoring")
        Group {
            ScoreLine("Perfect · Great · Good", "3 · 2 · 1")
            ScoreLine("Slide tile reached by dragging", "+2")
            ScoreLine("Whole slide in one drag", "+5")
            ScoreLine("Slide tile tapped on its own", "1")
            ScoreLine("Long tile, per beat held", "+1")
            ScoreLine("Long tile held to the end", "+2")
        }

        SectionTitle("About")
        Group {
            Row(verticalAlignment = Alignment.CenterVertically) {
                SongArt("lanefall", 48.dp, corner = 12.dp)
                Spacer(Modifier.width(Lf.m))
                Column {
                    Text("Lanefall", style = Lf.headline)
                    Text("Version ${BuildConfig.VERSION_NAME}", style = Lf.small, color = Palette.dim)
                }
            }
            Spacer(Modifier.height(Lf.s))
            Text(
                "Works offline. Songs, levels, scores and playlists are saved on this phone only. " +
                    "The internet is used only when you paste a Spotify link, to read song titles and artists. " +
                    "No audio is ever downloaded from Spotify, and there are no ads or purchases.",
                style = Lf.small, color = Palette.dim,
            )
        }
        Spacer(Modifier.height(Lf.xxl))
    }
}

@Composable
private fun Group(content: @Composable ColumnScope.() -> Unit) {
    GlassCard(Modifier.fillMaxWidth(), content = content)
}

@Composable
private fun ValueBadge(text: String) {
    Text(
        text,
        Modifier.clip(CircleShape).background(Palette.cyan.copy(alpha = 0.14f)).padding(horizontal = 12.dp, vertical = 6.dp),
        style = Lf.number.copy(fontSize = Lf.label.fontSize),
        color = Palette.cyan,
    )
}

@Composable
private fun ScoreLine(what: String, points: String) {
    Row(Modifier.fillMaxWidth().padding(vertical = 5.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(what, style = Lf.small, color = Palette.dim, modifier = Modifier.weight(1f))
        Text(points, style = Lf.number.copy(fontSize = Lf.label.fontSize), color = Palette.gold)
    }
}

@Composable
private fun Toggle(title: String, sub: String?, value: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable { onChange(!value) }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = Lf.headline)
            if (sub != null) Text(sub, style = Lf.small, color = Palette.dim)
        }
        Spacer(Modifier.width(Lf.m))
        LfSwitch(value, onChange)
    }
}

/** Plays clicks; you tap along; the median lag becomes your audio offset. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalComposeUiApi::class)
@SuppressLint("ReturnFromAwaitPointerEventScope")
@Composable
fun CalibrationScreen(repo: Repository, onDone: () -> Unit) {
    val player = remember {
        val pcm = Calibration.clickTrack()
        AudioPlayer { start -> MemoryReader(pcm, Calibration.SAMPLE_RATE, start) }
    }
    DisposableEffect(Unit) { onDispose { player.release() } }
    val taps = remember { mutableStateListOf<Double>() }
    var running by remember { mutableStateOf(false) }
    var beat by remember { mutableIntStateOf(-1) }
    val result = Calibration.estimateOffsetMs(taps)
    val end = Calibration.clickTimes.last() + 0.8

    LaunchedEffect(running) {
        while (running) {
            val now = System.nanoTime()
            player.sync(now)
            val t = player.songTime(now)
            beat = Calibration.clickTimes.indexOfLast { it <= t }
            if (t > end) running = false
            delay(16)
        }
        player.stop()
    }

    val pulse by animateFloatAsState(if (running && beat >= 0 && beat % 2 == 0) 1f else 0f, tween(120), label = "pulse")
    Column(
        Modifier.fillMaxSize().statusBarsPadding().padding(horizontal = Lf.l),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Row(Modifier.fillMaxWidth().padding(top = Lf.s), verticalAlignment = Alignment.CenterVertically) {
            RoundButton(Icons.AutoMirrored.Filled.ArrowBack, "Back", onDone, size = 42.dp)
        }
        ScreenHeader("Calibrate", subtitle = "Find your phone's audio delay", overline = "Timing")
        Text(
            "Use the headphones or speaker you play with. Press Start, then tap the pad on every click you hear " +
                "(${Calibration.CLICKS} clicks). Listen, don't watch.",
            style = Lf.body, color = Palette.dim, textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(Lf.xl))
        Text(
            if (running) "CLICK ${beat + 1} / ${Calibration.CLICKS}  ·  ${taps.size} TAPS" else "${taps.size} TAPS",
            style = Lf.overline, color = Palette.cyan,
        )
        Spacer(Modifier.height(Lf.m))
        Box(
            Modifier
                .size(240.dp)
                .scale(1f + 0.04f * pulse)
                .clip(CircleShape)
                .background(if (running) Palette.brand else Brush.linearGradient(listOf(Palette.card, Palette.cardHigh)))
                .border(2.dp, if (running) Color.White.copy(alpha = 0.5f) else Palette.stroke, CircleShape)
                .pointerInteropFilter { ev ->
                    if (ev.actionMasked == MotionEvent.ACTION_DOWN || ev.actionMasked == MotionEvent.ACTION_POINTER_DOWN) {
                        if (running) {
                            val nanos = if (Build.VERSION.SDK_INT >= 34) ev.eventTimeNanos else ev.eventTime * 1_000_000L
                            taps.add(player.songTime(nanos))
                        }
                    }
                    true
                },
            contentAlignment = Alignment.Center,
        ) {
            Text(if (running) "TAP" else "PAD", style = Lf.display, color = if (running) Palette.onBrand else Palette.faint)
        }
        Spacer(Modifier.height(Lf.xl))
        GradientButton(
            if (taps.isEmpty()) "Start" else "Try again",
            {
                taps.clear()
                player.playFrom(0.0)
                running = true
            },
            Modifier.fillMaxWidth(0.7f),
            enabled = !running,
        )
        if (!running && taps.isNotEmpty()) {
            Spacer(Modifier.height(Lf.l))
            if (result == null) {
                Text("Not enough steady taps to measure. Try again and tap on each click.", style = Lf.body, color = Palette.amber, textAlign = TextAlign.Center)
            } else {
                GlassCard(Modifier.fillMaxWidth(), highlight = Palette.cyan) {
                    Text("MEASURED OFFSET", style = Lf.overline, color = Palette.cyan)
                    Text("${if (result > 0) "+" else ""}$result ms", style = Lf.number.copy(fontSize = Lf.display.fontSize))
                    Spacer(Modifier.height(Lf.s))
                    GradientButton("Use this offset", {
                        repo.updateSettings { it.copy(offsetMs = result.coerceIn(-250, 250)) }
                        onDone()
                    }, Modifier.fillMaxWidth(), height = 46.dp)
                }
            }
        }
    }
}
