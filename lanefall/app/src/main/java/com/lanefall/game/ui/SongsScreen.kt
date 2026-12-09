package com.lanefall.game.ui

import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.lanefall.game.core.Difficulty
import com.lanefall.game.data.BestScore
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

fun songMeta(song: Song): String = listOfNotNull(
    song.artist.takeIf { it.isNotBlank() },
    formatTime(song.duration),
    "${song.bpm.toInt()} BPM",
).joinToString("  ·  ")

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
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Lf.l, end = Lf.l, bottom = 104.dp)) {
            item {
                ScreenHeader(
                    "Lanefall",
                    subtitle = "${lib.songs.size} songs  ·  pick a difficulty, then a song",
                    overline = "Your library",
                )
                DifficultyPicker(diff, { d -> repo.updateSettings { it.copy(lastDifficulty = d) } })
                builtin?.let {
                    Spacer(Modifier.height(Lf.m))
                    GlassCard(highlight = Palette.amber) {
                        Text(it, style = Lf.small, color = Palette.amber)
                        Spacer(Modifier.height(Lf.s))
                        LfProgress(null, Palette.amber)
                    }
                }
                if (imports.isNotEmpty()) {
                    SectionTitle("Importing", action = if (imports.any { it.done }) "Clear finished" else null, onAction = { repo.clearFinishedImports() })
                    Column(verticalArrangement = Arrangement.spacedBy(Lf.s)) {
                        for (job in imports) {
                            GlassCard(padding = PaddingValues(Lf.m)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(job.name, Modifier.weight(1f), style = Lf.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Pill(
                                        job.stage,
                                        when {
                                            job.error != null -> Palette.red
                                            job.done -> Palette.mint
                                            else -> Palette.cyan
                                        },
                                    )
                                }
                                if (job.error != null) Text(job.error, style = Lf.small, color = Palette.red, modifier = Modifier.padding(top = 4.dp))
                                else if (!job.done) LfProgress(job.progress, modifier = Modifier.padding(top = Lf.s))
                            }
                        }
                    }
                }
                if (lib.songs.size > 6) {
                    Spacer(Modifier.height(Lf.m))
                    LfTextField(query, { query = it }, "Search songs", leading = Icons.Default.Search)
                }
                SectionTitle("Songs")
            }
            val q = query.trim().lowercase()
            val shown = lib.songs.filter { q.isEmpty() || it.title.lowercase().contains(q) || it.artist.lowercase().contains(q) }
            if (shown.isEmpty()) item {
                EmptyNote(
                    if (lib.songs.isEmpty()) "The built-in songs are being prepared. Import your own music any time." else "No songs match \"$query\".",
                    title = if (lib.songs.isEmpty()) "Getting ready" else "Nothing found",
                    icon = LfIcons.Note,
                )
            }
            items(shown, key = { it.id }) { song ->
                SongRow(
                    song, lib.best(song.id, diff),
                    onClick = { selected = song },
                    onPlay = { startGame(ctx, listOf(song.id), 0, diff) },
                    modifier = Modifier.animateItem().padding(vertical = 5.dp),
                )
            }
        }
        GradientButton(
            "Import audio",
            { picker.launch(AUDIO_MIME) },
            Modifier.align(Alignment.BottomEnd).padding(Lf.l).shadow(18.dp, CircleShape, ambientColor = Palette.cyan, spotColor = Palette.violet),
            icon = LfIcons.Import,
            height = 54.dp,
        )
    }

    selected?.let { s -> SongSheet(repo, lib, s, diff, onClose = { selected = null }) }
}

@Composable
private fun SongRow(song: Song, best: BestScore?, onClick: () -> Unit, onPlay: () -> Unit, modifier: Modifier = Modifier) {
    GlassCard(modifier.fillMaxWidth(), onClick = onClick, padding = PaddingValues(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            SongArt(song.id, 58.dp)
            Spacer(Modifier.width(Lf.m))
            Column(Modifier.weight(1f)) {
                Text(song.title, style = Lf.headline, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(songMeta(song), style = Lf.small, color = Palette.dim, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Row(Modifier.padding(top = 5.dp), verticalAlignment = Alignment.CenterVertically) {
                    StarRow(best?.stars ?: 0, best?.crowns ?: 0, 13.dp)
                    if (best != null && best.score > 0) {
                        Spacer(Modifier.width(Lf.s))
                        Text("Best ${best.score}", style = Lf.small, color = Palette.faint)
                    }
                }
            }
            Spacer(Modifier.width(Lf.s))
            RoundButton(Icons.Default.PlayArrow, "Play", onPlay, primary = true, size = 46.dp)
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun SongSheet(repo: Repository, lib: Library, song: Song, startDiff: Difficulty, onClose: () -> Unit) {
    val ctx = LocalContext.current
    var diff by remember { mutableStateOf(startDiff) }
    var mode by remember { mutableIntStateOf(0) } // 0 main, 1 rename, 2 delete, 3 playlists
    var busy by remember { mutableStateOf(false) }
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    when (mode) {
        1 -> {
            var title by remember { mutableStateOf(song.title) }
            var artist by remember { mutableStateOf(song.artist) }
            AlertDialog(
                onDismissRequest = { mode = 0 },
                title = { Text("Rename song", style = Lf.title) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(Lf.s)) {
                        LfTextField(title, { title = it }, "Title")
                        LfTextField(artist, { artist = it }, "Artist")
                    }
                },
                confirmButton = {
                    GradientButton("Save", { repo.launchEdit { LibraryOps.renameSong(it, song.id, title, artist) }; onClose() }, height = 44.dp)
                },
                dismissButton = { TextButton(onClick = { mode = 0 }) { Text("Cancel", color = Palette.dim) } },
                containerColor = Palette.panel,
                shape = Lf.dialogShape,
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
                title = { Text("Add to playlist", style = Lf.title) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(Lf.s)) {
                        if (lib.playlists.isEmpty()) Text("No playlists yet. Create one in the Playlists tab.", style = Lf.body, color = Palette.dim)
                        for (p in lib.playlists) {
                            val has = song.id in p.songIds
                            GlassCard(
                                Modifier.fillMaxWidth(),
                                onClick = if (has) null else ({
                                    repo.launchEdit { LibraryOps.addSongs(it, p.id, listOf(song.id)) }
                                    Toast.makeText(ctx, "Added to ${p.name}", Toast.LENGTH_SHORT).show()
                                    mode = 0
                                }),
                                padding = PaddingValues(horizontal = Lf.l, vertical = Lf.m),
                                highlight = if (has) Palette.mint else null,
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(p.name, Modifier.weight(1f), style = Lf.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text(if (has) "Added" else "Add", style = Lf.label, color = if (has) Palette.mint else Palette.cyan)
                                }
                            }
                        }
                    }
                },
                confirmButton = { TextButton(onClick = { mode = 0 }) { Text("Done", color = Palette.cyan) } },
                containerColor = Palette.panel,
                shape = Lf.dialogShape,
            )
            return
        }
    }

    ModalBottomSheet(
        onDismissRequest = onClose,
        sheetState = sheet,
        containerColor = Palette.panel,
        contentColor = Palette.text,
        shape = Lf.sheetShape,
    ) {
        Column(Modifier.fillMaxWidth().padding(start = Lf.xl, end = Lf.xl, bottom = Lf.xl)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                SongArt(song.id, 88.dp, corner = 20.dp)
                Spacer(Modifier.width(Lf.l))
                Column(Modifier.weight(1f)) {
                    Text(if (song.builtin) "BUILT-IN SONG" else "YOUR SONG", style = Lf.overline, color = Palette.cyan)
                    Text(song.title, style = Lf.title, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    if (song.artist.isNotBlank()) Text(song.artist, style = Lf.small, color = Palette.dim, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Row(Modifier.padding(top = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Pill(formatTime(song.duration), Palette.dim)
                        Pill("${song.bpm.toInt()} BPM", Palette.dim)
                    }
                }
            }
            SectionTitle("Difficulty")
            Column(verticalArrangement = Arrangement.spacedBy(Lf.s)) {
                for (d in Difficulty.entries) {
                    val b = lib.best(song.id, d)
                    val on = d == diff
                    GlassCard(
                        Modifier.fillMaxWidth(),
                        onClick = { diff = d },
                        padding = PaddingValues(horizontal = Lf.l, vertical = Lf.m),
                        highlight = if (on) diffColor(d) else null,
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.size(10.dp).clip(CircleShape).background(diffColor(d)))
                            Spacer(Modifier.width(Lf.m))
                            Column(Modifier.weight(1f)) {
                                Text(d.label, style = Lf.headline, color = if (on) diffColor(d) else Palette.text)
                                Text(diffHint(d), style = Lf.small, color = Palette.faint)
                            }
                            StarRow(b?.stars ?: 0, b?.crowns ?: 0, 13.dp)
                            Spacer(Modifier.width(Lf.m))
                            Text(if (b != null && b.score > 0) "${b.score}" else "–", style = Lf.number.copy(fontSize = Lf.headline.fontSize), color = if (b != null) Palette.text else Palette.faint)
                        }
                    }
                }
            }
            Spacer(Modifier.height(Lf.l))
            GradientButton(
                "Play ${diff.label}",
                {
                    repo.updateSettings { it.copy(lastDifficulty = diff) }
                    startGame(ctx, listOf(song.id), 0, diff)
                    onClose()
                },
                Modifier.fillMaxWidth(),
                icon = Icons.Default.PlayArrow,
                height = 56.dp,
            )
            Spacer(Modifier.height(Lf.m))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(Lf.s), verticalArrangement = Arrangement.spacedBy(Lf.s)) {
                GhostButton("Add to playlist", { mode = 3 }, icon = LfIcons.Lists)
                if (!song.builtin) GhostButton("Rename", { mode = 1 }, icon = Icons.Default.Edit)
                GhostButton(
                    if (busy) "Rebuilding…" else "Rebuild levels",
                    {
                        busy = true
                        repo.scope.launch {
                            val ok = repo.regenerate(song.id)
                            busy = false
                            android.os.Handler(android.os.Looper.getMainLooper()).post {
                                Toast.makeText(ctx, if (ok) "Levels rebuilt" else "Could not rebuild levels", Toast.LENGTH_SHORT).show()
                            }
                        }
                    },
                    icon = Icons.Default.Refresh,
                    enabled = !busy,
                )
                if (!song.builtin) GhostButton("Delete", { mode = 2 }, icon = Icons.Default.Delete, color = Palette.red)
            }
        }
    }
}

/** A thin divider-free spacer row used between grouped items. */
@Composable
fun Hairline(modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth().height(1.dp).background(Palette.stroke))
}

@Composable
fun GlassChip(text: String, on: Boolean, color: androidx.compose.ui.graphics.Color, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Box(
        modifier.clip(CircleShape)
            .background(if (on) color.copy(alpha = 0.22f) else Palette.card)
            .border(1.dp, if (on) color.copy(alpha = 0.7f) else Palette.stroke, CircleShape)
            .clickable(onClick = onClick)
            .padding(vertical = 10.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = Lf.label, color = if (on) color else Palette.text)
    }
}
