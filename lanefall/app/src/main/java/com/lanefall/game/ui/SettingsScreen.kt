package com.lanefall.game.ui

import android.annotation.SuppressLint
import android.os.Build
import android.view.MotionEvent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp),
    ) {
        Text("Settings", Modifier.padding(top = 18.dp), fontSize = 28.sp, fontWeight = FontWeight.Black, color = Palette.cyan)

        SectionTitle("Timing")
        Card {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Audio offset", fontWeight = FontWeight.SemiBold)
                    Text("Raise it if tiles reach the line before you hear the note.", color = Palette.dim, fontSize = 12.sp)
                }
                Text("${if (s.offsetMs > 0) "+" else ""}${s.offsetMs} ms", color = Palette.cyan, fontWeight = FontWeight.Bold)
            }
            Slider(
                value = s.offsetMs.toFloat(),
                onValueChange = { v -> repo.updateSettings { it.copy(offsetMs = (v / 5).roundToInt() * 5) } },
                valueRange = -250f..250f,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilledTonalButton(onClick = onCalibrate) { Icon(LfIcons.Gauge, null); Text("  Calibrate by tapping") }
                FilledTonalButton(onClick = { repo.updateSettings { it.copy(offsetMs = 0) } }) { Text("Reset") }
            }
        }

        SectionTitle("Revives")
        Card {
            Text("Revives per run", fontWeight = FontWeight.SemiBold)
            Text("After a miss you can continue from 2 seconds before it, after a 3-second countdown. Free, no ads.", color = Palette.dim, fontSize = 12.sp)
            Spacer(Modifier.height(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                for (v in listOf(0, 1, 2, 3, 5, 10, -1)) {
                    val on = s.reviveLimit == v
                    Text(
                        if (v < 0) "∞" else v.toString(),
                        Modifier.weight(1f).clip(RoundedCornerShape(10.dp))
                            .background(if (on) Palette.cyan.copy(alpha = 0.22f) else Palette.panelHigh)
                            .clickable { repo.updateSettings { it.copy(reviveLimit = v) } }
                            .padding(vertical = 9.dp),
                        color = if (on) Palette.cyan else Palette.text,
                        textAlign = TextAlign.Center,
                        fontWeight = if (on) FontWeight.Bold else FontWeight.Normal,
                    )
                }
            }
        }

        SectionTitle("Gameplay")
        Card {
            Toggle("Strict taps", "Tapping an empty lane ends the run, like the classic game.", s.strict) { v -> repo.updateSettings { it.copy(strict = v) } }
            Toggle("Endless rounds", "After you clear a song it repeats faster; each extra round earns a crown (up to 3).", s.endless) { v -> repo.updateSettings { it.copy(endless = v) } }
            Text("Scroll speed  ×${"%.2f".format(s.speed)}", fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 8.dp))
            Slider(
                value = s.speed,
                onValueChange = { v -> repo.updateSettings { it.copy(speed = (v * 20).roundToInt() / 20f) } },
                valueRange = 0.7f..1.6f,
            )
            Toggle("Vibrate on a miss", null, s.haptics) { v -> repo.updateSettings { it.copy(haptics = v) } }
            Toggle("Show frame rate", null, s.showFps) { v -> repo.updateSettings { it.copy(showFps = v) } }
        }

        SectionTitle("About")
        Card {
            Text("Lanefall ${BuildConfig.VERSION_NAME}", fontWeight = FontWeight.SemiBold)
            Text(
                "Works offline. Songs, levels, scores and playlists are saved on this phone only. " +
                    "The internet is used only when you paste a Spotify link, to read song titles and artists. " +
                    "No audio is ever downloaded from Spotify, and there are no ads or purchases.",
                color = Palette.dim, fontSize = 12.sp,
            )
        }
        Spacer(Modifier.height(30.dp))
    }
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Palette.card).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) { content() }
}

@Composable
private fun Toggle(title: String, sub: String?, value: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().clickable { onChange(!value) }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, fontWeight = FontWeight.SemiBold)
            if (sub != null) Text(sub, color = Palette.dim, fontSize = 12.sp)
        }
        Switch(value, onChange)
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

    Scaffold(
        containerColor = Color.Transparent,
        contentColor = Palette.text,
        topBar = {
            TopAppBar(
                title = { Text("Calibrate timing") },
                navigationIcon = { IconButton(onClick = onDone) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { pad ->
        Column(
            Modifier.padding(pad).padding(16.dp).fillMaxSize(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                "Use the headphones or speaker you play with. Press Start, then tap the pad on every click you hear " +
                    "(${Calibration.CLICKS} clicks). Listen, don't watch.",
                color = Palette.dim, textAlign = TextAlign.Center, fontSize = 14.sp,
            )
            Text(
                if (running) "Click ${beat + 1} / ${Calibration.CLICKS} · ${taps.size} taps" else "${taps.size} taps",
                color = Palette.text,
            )
            Box(
                Modifier
                    .size(230.dp)
                    .clip(CircleShape)
                    .background(if (running) Palette.panelHigh else Palette.panel)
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
                Text(if (running) "TAP" else "Pad", color = if (running) Palette.cyan else Palette.dim, fontSize = 28.sp, fontWeight = FontWeight.Black)
            }
            Button(
                onClick = {
                    taps.clear()
                    player.playFrom(0.0)
                    running = true
                },
                enabled = !running,
                colors = ButtonDefaults.buttonColors(containerColor = Palette.cyan, contentColor = Color(0xFF00202A)),
            ) { Text(if (taps.isEmpty()) "Start" else "Try again") }
            if (!running && taps.isNotEmpty()) {
                if (result == null) {
                    Text("Not enough steady taps to measure. Try again and tap on each click.", color = Palette.amber, textAlign = TextAlign.Center)
                } else {
                    Text("Measured offset: ${if (result > 0) "+" else ""}$result ms", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Palette.cyan)
                    Button(onClick = {
                        repo.updateSettings { it.copy(offsetMs = result.coerceIn(-250, 250)) }
                        onDone()
                    }) { Text("Use this offset") }
                }
            }
        }
    }
}
