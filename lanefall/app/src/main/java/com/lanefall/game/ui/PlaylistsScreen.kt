package com.lanefall.game.ui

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
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.lanefall.game.data.Library
import com.lanefall.game.data.LibraryOps
import com.lanefall.game.data.Playlist
import com.lanefall.game.data.Repository
import com.lanefall.game.data.Settings
import com.lanefall.game.startGame
import java.util.UUID

private fun playPlaylist(ctx: android.content.Context, lib: Library, settings: Settings, p: Playlist, shuffle: Boolean) {
    val order = LibraryOps.playOrder(lib, p.id, shuffle)
    startGame(ctx, order, 0, settings.lastDifficulty, p.name)
}

@Composable
fun PlaylistsScreen(repo: Repository, lib: Library, settings: Settings, onOpen: (String) -> Unit) {
    val ctx = LocalContext.current
    var creating by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf<Playlist?>(null) }
    var deleting by remember { mutableStateOf<Playlist?>(null) }

    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Lf.l, end = Lf.l, bottom = 104.dp)) {
            item {
                ScreenHeader("Playlists", subtitle = "Play songs back to back at one difficulty", overline = "Sets")
                DifficultyPicker(settings.lastDifficulty, { d -> repo.updateSettings { it.copy(lastDifficulty = d) } })
                SectionTitle("${lib.playlists.size} playlists")
            }
            if (lib.playlists.isEmpty()) item {
                EmptyNote("Tap New playlist to make one, or import one from Spotify.", title = "No playlists yet", icon = LfIcons.Lists)
            }
            itemsIndexed(lib.playlists, key = { _, p -> p.id }) { i, p ->
                var menu by remember { mutableStateOf(false) }
                GlassCard(
                    Modifier.fillMaxWidth().animateItem().padding(vertical = 5.dp),
                    onClick = { onOpen(p.id) },
                    padding = PaddingValues(10.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        MosaicArt(p.songIds.take(4), 58.dp, p.id)
                        Spacer(Modifier.width(Lf.m))
                        Column(Modifier.weight(1f)) {
                            Text(p.name, style = Lf.headline, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text("${p.songIds.size} songs", style = Lf.small, color = Palette.dim)
                        }
                        RoundButton(LfIcons.Shuffle, "Shuffle play", { playPlaylist(ctx, lib, settings, p, shuffle = true) }, size = 40.dp, tint = Palette.violet)
                        Spacer(Modifier.width(6.dp))
                        RoundButton(Icons.Default.PlayArrow, "Play all", { playPlaylist(ctx, lib, settings, p, shuffle = false) }, primary = true, size = 44.dp)
                        Box {
                            IconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreVert, "More", tint = Palette.dim) }
                            DropdownMenu(menu, { menu = false }, containerColor = Palette.panelHigh, shape = Lf.controlShape) {
                                DropdownMenuItem({ Text("Rename") }, { menu = false; renaming = p })
                                DropdownMenuItem({ Text("Move up") }, { menu = false; repo.launchEdit { LibraryOps.movePlaylist(it, p.id, -1) } }, enabled = i > 0)
                                DropdownMenuItem({ Text("Move down") }, { menu = false; repo.launchEdit { LibraryOps.movePlaylist(it, p.id, 1) } }, enabled = i < lib.playlists.size - 1)
                                DropdownMenuItem({ Text("Delete", color = Palette.red) }, { menu = false; deleting = p })
                            }
                        }
                    }
                }
            }
        }
        GradientButton(
            "New playlist",
            { creating = true },
            Modifier.align(Alignment.BottomEnd).padding(Lf.l).shadow(18.dp, CircleShape, ambientColor = Palette.cyan, spotColor = Palette.violet),
            icon = Icons.Default.Add,
            height = 54.dp,
        )
    }
    if (creating) NameDialog("New playlist", "", "Create") { name ->
        creating = false
        if (name != null) repo.launchEdit { LibraryOps.createPlaylist(it, "pl-" + UUID.randomUUID().toString().take(10), name) }
    }
    renaming?.let { p ->
        NameDialog("Rename playlist", p.name, "Save") { name ->
            renaming = null
            if (name != null) repo.launchEdit { LibraryOps.renamePlaylist(it, p.id, name) }
        }
    }
    deleting?.let { p ->
        ConfirmDialog("Delete playlist?", "\"${p.name}\" will be deleted. Its songs stay in your library.", "Delete") { ok ->
            deleting = null
            if (ok) repo.launchEdit { LibraryOps.deletePlaylist(it, p.id) }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PlaylistDetailScreen(repo: Repository, lib: Library, settings: Settings, id: String, onBack: () -> Unit) {
    val ctx = LocalContext.current
    val p = lib.playlists.firstOrNull { it.id == id }
    if (p == null) {
        LaunchedEffect(Unit) { onBack() }
        return
    }
    var adding by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }

    LazyColumn(Modifier.fillMaxSize().statusBarsPadding(), contentPadding = PaddingValues(start = Lf.l, end = Lf.l, bottom = Lf.xxl)) {
        item {
            Row(Modifier.fillMaxWidth().padding(top = Lf.s), verticalAlignment = Alignment.CenterVertically) {
                RoundButton(Icons.AutoMirrored.Filled.ArrowBack, "Back", onBack, size = 42.dp)
                Spacer(Modifier.weight(1f))
                Box {
                    RoundButton(Icons.Default.MoreVert, "More", { menu = true }, size = 42.dp)
                    DropdownMenu(menu, { menu = false }, containerColor = Palette.panelHigh, shape = Lf.controlShape) {
                        DropdownMenuItem({ Text("Rename") }, { menu = false; renaming = true })
                        DropdownMenuItem({ Text("Shuffle saved order") }, { menu = false; repo.launchEdit { LibraryOps.shuffleSongs(it, p.id) } })
                        DropdownMenuItem({ Text("Delete playlist", color = Palette.red) }, { menu = false; deleting = true })
                    }
                }
            }
            Row(Modifier.padding(top = Lf.l), verticalAlignment = Alignment.CenterVertically) {
                MosaicArt(p.songIds.take(4), 104.dp, p.id)
                Spacer(Modifier.width(Lf.l))
                Column(Modifier.weight(1f)) {
                    Text("PLAYLIST", style = Lf.overline, color = Palette.cyan)
                    Text(p.name, style = Lf.title, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Text("${p.songIds.size} songs", style = Lf.small, color = Palette.dim)
                }
            }
            Row(Modifier.padding(vertical = Lf.l), horizontalArrangement = Arrangement.spacedBy(Lf.s), verticalAlignment = Alignment.CenterVertically) {
                GradientButton("Play all", { playPlaylist(ctx, lib, settings, p, false) }, Modifier.weight(1f), icon = Icons.Default.PlayArrow)
                GhostButton("Shuffle", { playPlaylist(ctx, lib, settings, p, true) }, icon = LfIcons.Shuffle, height = 52.dp)
                RoundButton(Icons.Default.Add, "Add songs", { adding = true }, size = 52.dp)
            }
            DifficultyPicker(settings.lastDifficulty, { d -> repo.updateSettings { it.copy(lastDifficulty = d) } })
            SectionTitle("Songs")
        }
        if (p.songIds.isEmpty()) item { EmptyNote("Tap + to put songs in it.", title = "This playlist is empty", icon = LfIcons.Note) }
        itemsIndexed(p.songIds, key = { i, sid -> "$i-$sid" }) { i, sid ->
            val song = lib.song(sid)
            GlassCard(
                Modifier.fillMaxWidth().animateItem().padding(vertical = 4.dp),
                onClick = { startGame(ctx, LibraryOps.playOrder(lib, p.id, false), i, settings.lastDifficulty, p.name) },
                padding = PaddingValues(start = Lf.m, top = 8.dp, bottom = 8.dp, end = 2.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("${i + 1}", style = Lf.number.copy(fontSize = Lf.label.fontSize), color = Palette.faint, modifier = Modifier.width(26.dp))
                    SongArt(sid, 42.dp, corner = 10.dp)
                    Spacer(Modifier.width(Lf.m))
                    SongTitle(song?.title ?: "(missing song)", song?.artist.orEmpty(), Modifier.weight(1f), style = Lf.label)
                    IconButton(onClick = { repo.launchEdit { LibraryOps.moveSong(it, p.id, i, i - 1) } }, enabled = i > 0) {
                        Icon(Icons.Default.KeyboardArrowUp, "Move up", tint = if (i > 0) Palette.dim else Palette.faint.copy(alpha = 0.4f))
                    }
                    IconButton(onClick = { repo.launchEdit { LibraryOps.moveSong(it, p.id, i, i + 1) } }, enabled = i < p.songIds.size - 1) {
                        Icon(Icons.Default.KeyboardArrowDown, "Move down", tint = if (i < p.songIds.size - 1) Palette.dim else Palette.faint.copy(alpha = 0.4f))
                    }
                    IconButton(onClick = { repo.launchEdit { LibraryOps.removeSongAt(it, p.id, i) } }) {
                        Icon(Icons.Default.Close, "Remove", tint = Palette.faint)
                    }
                }
            }
        }
    }

    if (adding) {
        val picked = remember { mutableStateListOf<String>() }
        AlertDialog(
            onDismissRequest = { adding = false },
            title = { Text("Add songs", style = Lf.title) },
            text = {
                Column(Modifier.heightIn(max = 440.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    val candidates = lib.songs.filter { it.id !in p.songIds }
                    if (candidates.isEmpty()) Text("Every song is already in this playlist.", style = Lf.body, color = Palette.dim)
                    for (s in candidates) {
                        val on = s.id in picked
                        GlassCard(
                            Modifier.fillMaxWidth(),
                            onClick = { if (on) picked.remove(s.id) else picked.add(s.id) },
                            padding = PaddingValues(8.dp),
                            highlight = if (on) Palette.cyan else null,
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                SongArt(s.id, 38.dp, corner = 9.dp)
                                Spacer(Modifier.width(Lf.m))
                                SongTitle(s.title, s.artist, Modifier.weight(1f), style = Lf.label)
                                Checkbox(on, { if (it) picked.add(s.id) else picked.remove(s.id) })
                            }
                        }
                    }
                }
            },
            confirmButton = {
                GradientButton("Add ${picked.size}", {
                    val ids = picked.toList()
                    repo.launchEdit { LibraryOps.addSongs(it, p.id, ids) }
                    adding = false
                }, height = 44.dp, enabled = picked.isNotEmpty())
            },
            dismissButton = { TextButton(onClick = { adding = false }) { Text("Cancel", color = Palette.dim) } },
            containerColor = Palette.panel,
            shape = Lf.dialogShape,
        )
    }
    if (renaming) NameDialog("Rename playlist", p.name, "Save") { name ->
        renaming = false
        if (name != null) repo.launchEdit { LibraryOps.renamePlaylist(it, p.id, name) }
    }
    if (deleting) ConfirmDialog("Delete playlist?", "\"${p.name}\" will be deleted. Its songs stay in your library.", "Delete") { ok ->
        deleting = false
        if (ok) { repo.launchEdit { LibraryOps.deletePlaylist(it, p.id) }; onBack() }
    }
}
