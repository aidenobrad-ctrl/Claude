package com.lanefall.game.ui

import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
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
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.lanefall.game.core.Difficulty
import com.lanefall.game.data.Library
import com.lanefall.game.data.LibraryOps
import com.lanefall.game.data.Repository
import com.lanefall.game.data.Settings
import com.lanefall.game.data.Song
import com.lanefall.game.startGame
import kotlinx.coroutines.launch

/** MIME types offered in the file picker. */
val AUDIO_MIME = arrayOf(
    "audio/*", "application/ogg", "application/x-flac", "audio/flac", "audio/x-flac",
    "audio/mp4", "audio/x-m4a", "audio/wav", "audio/x-wav",
)

@Composable
fun SongsScreen(repo: Repository, lib: Library, settings: Settings) {
    val ctx = LocalContext.current
    val imports by repo.imports.collectAsStateWithLifecycle()
    val builtin by repo.builtinStatus.collectAsStateWithLifecycle()
    var query by remember { mutableStateOf("") }
    var selected by remember { mutableStateOf<Song?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris: List<Uri> ->
        for (u in uris) {
            try { ctx.contentResolver.takePersistableUriPermission(u, Intent.FLAG_GRANT_READ_URI_PERMISSION) } catch (_: Exception) {}
        }
        repo.importAll(uris)
    }
    val diff = settings.lastDifficulty

    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
            item {
                Row(Modifier.fillMaxWidth().padding(top = 18.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Lanefall", fontSize = 30.sp, fontWeight = FontWeight.Black, color = Palette.cyan)
                    Spacer(Modifier.width(10.dp))
                    Text("${lib.songs.size} songs", color = Palette.dim, fontSize = 13.sp)
                }
                Text("Pick a difficulty, then a song.", color = Palette.dim, fontSize = 13.sp)
                Spacer(Modifier.height(10.dp))
                DifficultyPicker(diff, { d -> repo.updateSettings { it.copy(lastDifficulty = d) } })
                builtin?.let {
                    Spacer(Modifier.height(10.dp))
                    Text(it, color = Palette.amber, fontSize = 13.sp)
                    LinearProgressIndicator(Modifier.fillMaxWidth().padding(top = 4.dp), color = Palette.amber)
                }
                if (imports.isNotEmpty()) {
                    SectionTitle("Imports")
                    for (job in imports) {
                        Column(
                            Modifier.fillMaxWidth().padding(vertical = 3.dp)
                                .clip(RoundedCornerShape(12.dp)).background(Palette.card).padding(10.dp),
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(job.name, Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 14.sp)
                                Text(
                                    job.stage,
                                    color = when {
                                        job.error != null -> Palette.red
                                        job.done -> Palette.cyan
                                        else -> Palette.dim
                                    },
                                    fontSize = 12.sp,
                                )
                            }
                            if (job.error != null) Text(job.error, color = Palette.red, fontSize = 12.sp)
                            else if (!job.done) LinearProgressIndicator(
                                progress = { job.progress }, modifier = Modifier.fillMaxWidth().padding(top = 6.dp), color = Palette.cyan,
                            )
                        }
                    }
                    if (imports.any { it.done }) {
                        TextButton(onClick = { repo.clearFinishedImports() }) { Text("Clear finished") }
                    }
                }
                if (lib.songs.size > 6) {
                    OutlinedTextField(
                        query, { query = it }, Modifier.fillMaxWidth().padding(top = 10.dp),
                        placeholder = { Text("Search songs") }, singleLine = true,
                    )
                }
                SectionTitle("Library")
            }
            val q = query.trim().lowercase()
            val shown = lib.songs.filter { q.isEmpty() || it.title.lowercase().contains(q) || it.artist.lowercase().contains(q) }
            if (shown.isEmpty()) item { EmptyNote(if (lib.songs.isEmpty()) "Preparing songs…" else "No songs match.") }
            items(shown, key = { it.id }) { song ->
                SongRow(song, lib.best(song.id, diff), onClick = { selected = song }, onPlay = {
                    startGame(ctx, listOf(song.id), 0, diff)
                })
            }
            item { Spacer(Modifier.height(90.dp)) }
        }
        ExtendedFloatingActionButton(
            onClick = { picker.launch(AUDIO_MIME) },
            modifier = Modifier.align(Alignment.BottomEnd).padding(16.dp),
            containerColor = Palette.cyan,
            contentColor = Color(0xFF00202A),
            icon = { Icon(LfIcons.Import, null) },
            text = { Text("Import audio", fontWeight = FontWeight.Bold) },
        )
    }

    selected?.let { s ->
        SongDialog(repo, lib, s, diff, onClose = { selected = null })
    }
}

@Composable
private fun SongRow(song: Song, best: com.lanefall.game.data.BestScore?, onClick: () -> Unit, onPlay: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .padding(vertical = 4.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Palette.card)
            .clickable(onClick = onClick)
            .padding(start = 14.dp, end = 4.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(song.title, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            val sub = listOfNotNull(
                song.artist.takeIf { it.isNotBlank() },
                formatTime(song.duration),
                "${song.bpm.toInt()} BPM",
            ).joinToString(" · ")
            Text(sub, color = Palette.dim, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Column(horizontalAlignment = Alignment.End) {
            Text(stars(best?.stars ?: 0, best?.crowns ?: 0), color = Palette.amber, fontSize = 13.sp)
            if (best != null && best.score > 0) Text("Best ${best.score}", color = Palette.dim, fontSize = 11.sp)
        }
        Box(
            Modifier.padding(start = 10.dp, end = 6.dp).size(44.dp).clip(CircleShape)
                .background(Palette.cyan).clickable(onClick = onPlay),
            contentAlignment = Alignment.Center,
        ) { Icon(Icons.Default.PlayArrow, "Play", tint = Color(0xFF1B1E5C)) }
    }
}

@Composable
private fun SongDialog(repo: Repository, lib: Library, song: Song, startDiff: Difficulty, onClose: () -> Unit) {
    val ctx = LocalContext.current
    var diff by remember { mutableStateOf(startDiff) }
    var mode by remember { mutableStateOf(0) } // 0 main, 1 rename, 2 delete, 3 playlists
    var busy by remember { mutableStateOf(false) }
    when (mode) {
        1 -> {
            var title by remember { mutableStateOf(song.title) }
            var artist by remember { mutableStateOf(song.artist) }
            AlertDialog(
                onDismissRequest = { mode = 0 },
                title = { Text("Rename song") },
                text = {
                    Column {
                        OutlinedTextField(title, { title = it }, label = { Text("Title") }, singleLine = true)
                        OutlinedTextField(artist, { artist = it }, label = { Text("Artist") }, singleLine = true)
                    }
                },
                confirmButton = {
                    TextButton(onClick = { repo.launchEdit { LibraryOps.renameSong(it, song.id, title, artist) }; onClose() }) { Text("Save") }
                },
                dismissButton = { TextButton(onClick = { mode = 0 }) { Text("Cancel") } },
                containerColor = Palette.panel,
            )
            return
        }
        2 -> {
            ConfirmDialog("Delete song?", "\"${song.title}\" and its scores will be removed from Lanefall. The original file on your phone is not touched.", "Delete") { ok ->
                if (ok) { repo.scope.launch { repo.deleteSong(song.id) }; onClose() } else mode = 0
            }
            return
        }
        3 -> {
            AlertDialog(
                onDismissRequest = { mode = 0 },
                title = { Text("Add to playlist") },
                text = {
                    Column {
                        if (lib.playlists.isEmpty()) Text("No playlists yet. Create one in the Playlists tab.", color = Palette.dim)
                        for (p in lib.playlists) {
                            val has = song.id in p.songIds
                            Text(
                                (if (has) "✓ " else "+ ") + p.name,
                                Modifier.fillMaxWidth().clickable(enabled = !has) {
                                    repo.launchEdit { LibraryOps.addSongs(it, p.id, listOf(song.id)) }
                                    Toast.makeText(ctx, "Added to ${p.name}", Toast.LENGTH_SHORT).show()
                                    mode = 0
                                }.padding(vertical = 10.dp),
                                color = if (has) Palette.dim else Palette.text,
                            )
                        }
                    }
                },
                confirmButton = { TextButton(onClick = { mode = 0 }) { Text("Done") } },
                containerColor = Palette.panel,
            )
            return
        }
    }
    AlertDialog(
        onDismissRequest = onClose,
        containerColor = Palette.panel,
        title = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(song.title, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    if (song.artist.isNotBlank()) Text(song.artist, color = Palette.dim, fontSize = 14.sp)
                }
                IconButton(onClick = onClose) { Icon(Icons.Default.Close, "Close") }
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("${formatTime(song.duration)} · ${song.bpm.toInt()} BPM" + if (song.builtin) " · built-in" else "", color = Palette.dim, fontSize = 13.sp)
                Spacer(Modifier.height(4.dp))
                for (d in Difficulty.entries) {
                    val b = lib.best(song.id, d)
                    Row(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(if (d == diff) diffColor(d).copy(alpha = 0.18f) else Palette.panelHigh)
                            .clickable { diff = d }.padding(horizontal = 12.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(d.label, Modifier.weight(1f), color = if (d == diff) diffColor(d) else Palette.text, fontWeight = FontWeight.SemiBold)
                        Text(stars(b?.stars ?: 0, b?.crowns ?: 0), color = Palette.amber, fontSize = 13.sp)
                        Spacer(Modifier.width(8.dp))
                        Text(if (b != null) "${b.score}" else "–", color = Palette.dim, fontSize = 13.sp)
                    }
                }
                Spacer(Modifier.height(6.dp))
                Button(
                    onClick = {
                        repo.updateSettings { it.copy(lastDifficulty = diff) }
                        startGame(ctx, listOf(song.id), 0, diff)
                        onClose()
                    },
                    modifier = Modifier.fillMaxWidth().height(50.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Palette.cyan, contentColor = Color(0xFF00202A)),
                    shape = RoundedCornerShape(14.dp),
                ) { Text("Play ${diff.label}", fontWeight = FontWeight.Bold, fontSize = 16.sp) }
                Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    TextButton(onClick = { mode = 3 }) { Text("Add to playlist", fontSize = 13.sp) }
                    if (!song.builtin) TextButton(onClick = { mode = 1 }) { Text("Rename", fontSize = 13.sp) }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    TextButton(enabled = !busy, onClick = {
                        busy = true
                        repo.scope.launch {
                            val ok = repo.regenerate(song.id)
                            busy = false
                            android.os.Handler(android.os.Looper.getMainLooper()).post {
                                Toast.makeText(ctx, if (ok) "Levels rebuilt" else "Could not rebuild levels", Toast.LENGTH_SHORT).show()
                            }
                        }
                    }) { Text(if (busy) "Rebuilding…" else "Rebuild levels", fontSize = 13.sp) }
                    if (!song.builtin) TextButton(onClick = { mode = 2 }) { Text("Delete", color = Palette.red, fontSize = 13.sp) }
                }
            }
        },
        confirmButton = {},
    )
}
