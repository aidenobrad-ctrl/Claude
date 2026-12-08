package com.lanefall.game

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import com.lanefall.game.core.Difficulty
import com.lanefall.game.data.Repository
import com.lanefall.game.game.GameActivity
import com.lanefall.game.ui.CalibrationScreen
import com.lanefall.game.ui.LanefallTheme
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
        super.onCreate(savedInstanceState)
        val repo = (application as LanefallApp).repo
        lifecycleScope.launch {
            repo.ensureBuiltins()
            repo.updateOldLevels()
        }
        readShare(intent)
        setContent {
            LanefallTheme {
                Box(Modifier.fillMaxSize().background(Palette.backdrop)) { AppRoot(repo, sharedText) }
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
        bottomBar = {
            NavigationBar(containerColor = Palette.bar) {
                for (t in Tab.entries) {
                    val icon: ImageVector = when (t) {
                        Tab.SONGS -> LfIcons.Note
                        Tab.PLAYLISTS -> LfIcons.Lists
                        Tab.SPOTIFY -> LfIcons.Link
                        Tab.SETTINGS -> Icons.Default.Settings
                    }
                    NavigationBarItem(
                        selected = tab == t,
                        onClick = { tab = t },
                        icon = { Icon(icon, contentDescription = t.label) },
                        label = { Text(t.label) },
                        colors = NavigationBarItemDefaults.colors(
                            selectedIconColor = Palette.cyan,
                            selectedTextColor = Palette.cyan,
                            indicatorColor = Palette.panelHigh,
                            unselectedIconColor = Palette.dim,
                            unselectedTextColor = Palette.dim,
                        ),
                    )
                }
            }
        },
    ) { pad ->
        Box(Modifier.padding(pad)) {
            when (tab) {
                Tab.SONGS -> SongsScreen(repo, lib, settings)
                Tab.PLAYLISTS -> PlaylistsScreen(repo, lib, settings, onOpen = { detail = Detail.PlaylistView(it) })
                Tab.SPOTIFY -> SpotifyScreen(repo, lib, shared)
                Tab.SETTINGS -> SettingsScreen(repo, settings, onCalibrate = { detail = Detail.Calibrate })
            }
        }
    }
}
