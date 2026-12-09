package com.lanefall.game

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import com.lanefall.game.core.Difficulty
import com.lanefall.game.data.Repository
import com.lanefall.game.game.GameActivity
import com.lanefall.game.ui.CalibrationScreen
import com.lanefall.game.ui.LanefallBackdrop
import com.lanefall.game.ui.LanefallTheme
import com.lanefall.game.ui.Lf
import com.lanefall.game.ui.LfIcons
import com.lanefall.game.ui.Palette
import com.lanefall.game.ui.PlaylistDetailScreen
import com.lanefall.game.ui.PlaylistsScreen
import com.lanefall.game.ui.SettingsScreen
import com.lanefall.game.ui.SongsScreen
import com.lanefall.game.ui.SpotifyScreen
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    private val sharedText = mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        val repo = (application as LanefallApp).repo
        lifecycleScope.launch {
            repo.ensureBuiltins()
            repo.updateOldLevels()
        }
        readShare(intent)
        setContent {
            LanefallTheme {
                Box(Modifier.fillMaxSize().background(Palette.night)) {
                    LanefallBackdrop()
                    AppRoot(repo, sharedText)
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readShare(intent)
    }

    private fun readShare(i: Intent?) {
        if (i?.action == Intent.ACTION_SEND) sharedText.value = i.getStringExtra(Intent.EXTRA_TEXT)
    }
}

enum class Tab(val label: String) { SONGS("Songs"), PLAYLISTS("Playlists"), SPOTIFY("Spotify"), SETTINGS("Settings") }

sealed class Detail {
    data class PlaylistView(val id: String) : Detail()
    data object Calibrate : Detail()
}

/** Starts a run of [queue] from [index]. */
fun startGame(ctx: Context, queue: List<String>, index: Int, d: Difficulty, playlist: String? = null) {
    if (queue.isEmpty()) {
        Toast.makeText(ctx, "Nothing to play yet", Toast.LENGTH_SHORT).show()
        return
    }
    ctx.startActivity(GameActivity.intent(ctx, queue, index, d, playlist))
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AppRoot(repo: Repository, shared: MutableState<String?>) {
    var tab by rememberSaveable { mutableStateOf(Tab.SONGS) }
    var detail by remember { mutableStateOf<Detail?>(null) }
    val lib by repo.library.collectAsStateWithLifecycle()
    val settings by repo.settings.collectAsStateWithLifecycle()

    LaunchedEffect(shared.value) {
        if (shared.value != null) { detail = null; tab = Tab.SPOTIFY }
    }
    BackHandler(enabled = detail != null) { detail = null }

    when (val d = detail) {
        is Detail.PlaylistView -> {
            PlaylistDetailScreen(repo, lib, settings, d.id, onBack = { detail = null })
            return
        }
        Detail.Calibrate -> {
            CalibrationScreen(repo, onDone = { detail = null })
            return
        }
        null -> Unit
    }

    Scaffold(
        containerColor = Color.Transparent,
        contentColor = Palette.text,
        bottomBar = { LfTabBar(tab) { tab = it } },
    ) { pad ->
        Box(Modifier.padding(pad)) {
            AnimatedContent(tab, transitionSpec = { fadeIn(tween(180)) togetherWith fadeOut(tween(120)) }, label = "tab") { t ->
                when (t) {
                    Tab.SONGS -> SongsScreen(repo, lib, settings)
                    Tab.PLAYLISTS -> PlaylistsScreen(repo, lib, settings, onOpen = { detail = Detail.PlaylistView(it) })
                    Tab.SPOTIFY -> SpotifyScreen(repo, lib, shared)
                    Tab.SETTINGS -> SettingsScreen(repo, settings, onCalibrate = { detail = Detail.Calibrate })
                }
            }
        }
    }
}

/** A floating glass tab bar; the chosen tab sits on a tinted pill. */
@Composable
private fun LfTabBar(tab: Tab, onTab: (Tab) -> Unit) {
    val shape = RoundedCornerShape(26.dp)
    Row(
        Modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(horizontal = Lf.m, vertical = Lf.s)
            .shadow(20.dp, shape, ambientColor = Color.Black, spotColor = Color.Black)
            .clip(shape)
            .background(Palette.bar)
            .border(1.dp, Palette.stroke, shape)
            .padding(6.dp),
    ) {
        for (t in Tab.entries) {
            val on = t == tab
            val icon: ImageVector = when (t) {
                Tab.SONGS -> LfIcons.Note
                Tab.PLAYLISTS -> LfIcons.Lists
                Tab.SPOTIFY -> LfIcons.Link
                Tab.SETTINGS -> Icons.Default.Settings
            }
            val bg by animateColorAsState(if (on) Palette.cyan.copy(alpha = 0.15f) else Color.Transparent, tween(200), label = "tabBg")
            val fg by animateColorAsState(if (on) Palette.cyan else Palette.dim, tween(200), label = "tabFg")
            Column(
                Modifier.weight(1f).clip(RoundedCornerShape(20.dp)).background(bg).clickable { onTab(t) }.padding(vertical = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Icon(icon, contentDescription = t.label, tint = fg, modifier = Modifier.size(22.dp))
                Text(t.label, style = Lf.overline.copy(fontSize = 10.sp, letterSpacing = 0.6.sp), color = fg)
            }
        }
    }
}
