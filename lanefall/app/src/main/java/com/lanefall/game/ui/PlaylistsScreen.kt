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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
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
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
            item {
                Text("Playlists", Modifier.padding(top = 18.dp), fontSize = 28.sp, fontWeight = FontWeight.Black, color = Palette.cyan)
                Text("Play all runs songs back to back at the difficulty below.", color = Palette.dim, fontSize = 13.sp)
                Spacer(Modifier.height(10.dp))
                DifficultyPicker(settings.lastDifficulty, { d -> repo.updateSettings { it.copy(lastDifficulty = d) } })
                Spacer(Modifier.height(8.dp))
            }
            if (lib.playlists.isEmpty()) item { EmptyNote("No playlists yet. Tap \"New playlist\" to make one, or import one from Spotify.") }
            itemsIndexed(lib.playlists, key = { _, p -> p.id }) { i, p ->
                var menu by remember { mutableStateOf(false) }
                Row(
                    Modifier.fillMaxWidth().padding(vertical = 4.dp).clip(RoundedCornerShape(16.dp))
                        .background(Palette.card).clickable { onOpen(p.id) }
                        .padding(start = 14.dp, top = 8.dp, bottom = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(p.name, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text("${p.songIds.size} songs", color = Palette.dim, fontSize = 12.sp)
                    }
                    IconButton(onClick = { playPlaylist(ctx, lib, settings, p, shuffle = true) }) { Icon(LfIcons.Shuffle, "Shuffle play", tint = Palette.violet) }
                    IconButton(onClick = { playPlaylist(ctx, lib, settings, p, shuffle = false) }) { Icon(Icons.Default.PlayArrow, "Play all", tint = Palette.cyan) }
                    Box {
                        IconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreVert, "More") }
                        DropdownMenu(menu, { menu = false }) {
                            DropdownMenuItem({ Text("Rename") }, { menu = false; renaming = p })
                            DropdownMenuItem({ Text("Move up") }, { menu = false; repo.launchEdit { LibraryOps.movePlaylist(it, p.id, -1) } }, enabled = i > 0)
                            DropdownMenuItem({ Text("Move down") }, { menu = false; repo.launchEdit { LibraryOps.movePlaylist(it, p.id, 1) } }, enabled = i < lib.playlists.size - 1)
                            DropdownMenuItem({ Text("Delete", color = Palette.red) }, { menu = false; deleting = p })
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(90.dp)) }
        }
        ExtendedFloatingActionButton(
            onClick = { creating = true },
            modifier = Modifier.align(Alignment.BottomEnd).padding(16.dp),
            containerColor = Palette.cyan, contentColor = Color(0xFF00202A),
            icon = { Icon(Icons.Default.Add, null) },
            text = { Text("New playlist", fontWeight = FontWeight.Bold) },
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

    Scaffold(
        containerColor = Color.Transparent,
        contentColor = Palette.text,
        topBar = {
            TopAppBar(
                title = { Text(p.name, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") } },
                actions = {
                    Box {
                        IconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreVert, "More") }
                        DropdownMenu(menu, { menu = false }) {
                            DropdownMenuItem({ Text("Rename") }, { menu = false; renaming = true })
                            DropdownMenuItem({ Text("Shuffle saved order") }, { menu = false; repo.launchEdit { LibraryOps.shuffleSongs(it, p.id) } })
                            DropdownMenuItem({ Text("Delete playlist", color = Palette.red) }, { menu = false; deleting = true })
                        }
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { pad ->
        LazyColumn(Modifier.padding(pad).padding(horizontal = 16.dp).fillMaxSize()) {
            item {
                DifficultyPicker(settings.lastDifficulty, { d -> repo.updateSettings { it.copy(lastDifficulty = d) } })
                Row(Modifier.padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilledTonalButton(onClick = { playPlaylist(ctx, lib, settings, p, false) }) {
                        Icon(Icons.Default.PlayArrow, null); Spacer(Modifier.width(4.dp)); Text("Play all")
                    }
                    FilledTonalButton(onClick = { playPlaylist(ctx, lib, settings, p, true) }) {
                        Icon(LfIcons.Shuffle, null); Spacer(Modifier.width(4.dp)); Text("Shuffle")
                    }
                    FilledTonalButton(onClick = { adding = true }) {
                        Icon(Icons.Default.Add, null); Spacer(Modifier.width(4.dp)); Text("Add")
                    }
                }
            }
            if (p.songIds.isEmpty()) item { EmptyNote("This playlist is empty. Tap Add to put songs in it.") }
            itemsIndexed(p.songIds, key = { i, sid -> "$i-$sid" }) { i, sid ->
                val song = lib.song(sid)
                Row(
                    Modifier.fillMaxWidth().padding(vertical = 3.dp).clip(RoundedCornerShape(14.dp))
                        .background(Palette.card).clickable {
                            startGame(ctx, LibraryOps.playOrder(lib, p.id, false), i, settings.lastDifficulty, p.name)
                        }.padding(start = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text("${i + 1}", color = Palette.dim, modifier = Modifier.width(26.dp), fontSize = 13.sp)
                    Column(Modifier.weight(1f)) {
                        Text(song?.title ?: "(missing song)", maxLines = 1, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.SemiBold)
                        if (!song?.artist.isNullOrBlank()) Text(song!!.artist, color = Palette.dim, fontSize = 12.sp, maxLines = 1)
                    }
                    IconButton(onClick = { repo.launchEdit { LibraryOps.moveSong(it, p.id, i, i - 1) } }, enabled = i > 0) {
                        Icon(Icons.Default.KeyboardArrowUp, "Move up")
                    }
                    IconButton(onClick = { repo.launchEdit { LibraryOps.moveSong(it, p.id, i, i + 1) } }, enabled = i < p.songIds.size - 1) {
                        Icon(Icons.Default.KeyboardArrowDown, "Move down")
                    }
                    IconButton(onClick = { repo.launchEdit { LibraryOps.removeSongAt(it, p.id, i) } }) {
                        Icon(Icons.Default.Close, "Remove", tint = Palette.dim)
                    }
                }
            }
            item { Spacer(Modifier.height(40.dp)) }
        }
    }

    if (adding) {
        val picked = remember { mutableStateListOf<String>() }
        AlertDialog(
            onDismissRequest = { adding = false },
            title = { Text("Add songs") },
            text = {
                Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState())) {
                    val candidates = lib.songs.filter { it.id !in p.songIds }
                    if (candidates.isEmpty()) Text("Every song is already in this playlist.", color = Palette.dim)
                    for (s in candidates) {
                        Row(
                            Modifier.fillMaxWidth().clickable { if (s.id in picked) picked.remove(s.id) else picked.add(s.id) },
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Checkbox(s.id in picked, { if (it) picked.add(s.id) else picked.remove(s.id) })
                            Column {
                                Text(s.title, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                if (s.artist.isNotBlank()) Text(s.artist, color = Palette.dim, fontSize = 12.sp, maxLines = 1)
                            }
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    val ids = picked.toList()
                    repo.launchEdit { LibraryOps.addSongs(it, p.id, ids) }
                    adding = false
                }) { Text("Add ${picked.size}") }
            },
            dismissButton = { TextButton(onClick = { adding = false }) { Text("Cancel") } },
            containerColor = Palette.panel,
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
