package com.lanefall.game.ui

import android.Manifest
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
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
import androidx.core.content.ContextCompat
import com.lanefall.game.data.Library
import com.lanefall.game.data.Repository
import com.lanefall.game.spotify.LocalAudio
import com.lanefall.game.spotify.LocalMatcher
import com.lanefall.game.spotify.Match
import com.lanefall.game.spotify.MediaScanner
import com.lanefall.game.spotify.Spotify
import com.lanefall.game.spotify.SpotifyKind
import com.lanefall.game.spotify.SpotifyList
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val audioPermission = if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO else Manifest.permission.READ_EXTERNAL_STORAGE

/** Songs already in Lanefall, as match candidates. */
private fun libraryPool(lib: Library) = lib.songs.map {
    LocalAudio("lib:${it.id}", it.title, it.artist, it.originalName.ifEmpty { it.title }, (it.duration * 1000).toLong(), null, it.id)
}

@Composable
fun SpotifyScreen(repo: Repository, lib: Library, shared: MutableState<String?>) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var link by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var list by remember { mutableStateOf<SpotifyList?>(null) }
    var pool by remember { mutableStateOf<List<LocalAudio>?>(null) }
    var scanning by remember { mutableStateOf(false) }
    val matches = remember { mutableStateListOf<Match?>() }
    var makePlaylist by remember { mutableStateOf(true) }
    var editing by remember { mutableIntStateOf(-1) }
    var pickingFor by remember { mutableIntStateOf(-1) }
    var importing by remember { mutableStateOf(false) }

    fun runMatch(files: List<LocalAudio>) {
        val l = list ?: return
        val all = libraryPool(lib) + files
        pool = all
        scope.launch {
            val m = withContext(Dispatchers.Default) { LocalMatcher.matchAll(l.tracks, all) }
            matches.clear(); matches.addAll(m)
            scanning = false
        }
    }

    fun fetch(text: String) {
        error = null; loading = true; list = null; pool = null; matches.clear()
        scope.launch {
            try {
                val l = withContext(Dispatchers.IO) { Spotify.fetch(text.trim()) }
                list = l
                makePlaylist = l.kind != SpotifyKind.TRACK
            } catch (e: Exception) {
                error = when (e) {
                    is java.net.UnknownHostException -> "No internet connection. The Spotify import is the only part of Lanefall that needs it."
                    else -> e.message ?: "Could not read that link"
                }
            } finally {
                loading = false
            }
        }
    }

    val scanStore = {
        scanning = true
        scope.launch { runMatch(withContext(Dispatchers.IO) { MediaScanner.scanMediaStore(ctx) }) }
        Unit
    }
    val permLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        if (ok) scanStore() else error = "Without access to audio files, choose a music folder instead."
    }
    val treeLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { tree: Uri? ->
        if (tree != null) {
            try { ctx.contentResolver.takePersistableUriPermission(tree, Intent.FLAG_GRANT_READ_URI_PERMISSION) } catch (_: Exception) {}
            scanning = true
            scope.launch { runMatch(withContext(Dispatchers.IO) { MediaScanner.scanTree(ctx, tree) }) }
        }
    }
    val fileLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { u: Uri? ->
        val i = pickingFor
        pickingFor = -1
        if (u != null && i in matches.indices) {
            try { ctx.contentResolver.takePersistableUriPermission(u, Intent.FLAG_GRANT_READ_URI_PERMISSION) } catch (_: Exception) {}
            val name = repo.displayName(u)
            matches[i] = Match(LocalAudio(u.toString(), "", "", name, 0, u.toString()), 1.0)
        }
    }

    LaunchedEffect(shared.value) {
        val s = shared.value ?: return@LaunchedEffect
        shared.value = null
        link = s
        fetch(s)
    }

    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Lf.l, end = Lf.l, bottom = Lf.xxl)) {
        item {
            ScreenHeader("Spotify", subtitle = "Bring in a list by title and artist", overline = "Link a list")
            GlassCard(Modifier.fillMaxWidth()) {
                Text(
                    "Paste a track, album or playlist link. Lanefall reads only the song titles and artists, then finds " +
                        "those songs among the audio files on your phone. Nothing is downloaded or recorded from Spotify.",
                    style = Lf.small, color = Palette.dim,
                )
                Spacer(Modifier.height(Lf.m))
                LfTextField(link, { link = it }, "https://open.spotify.com/playlist/…", leading = LfIcons.Link)
                Row(Modifier.padding(top = Lf.m), horizontalArrangement = Arrangement.spacedBy(Lf.s), verticalAlignment = Alignment.CenterVertically) {
                    GhostButton("Paste", {
                        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                        val t = cm.primaryClip?.getItemAt(0)?.coerceToText(ctx)?.toString()
                        if (t.isNullOrBlank()) Toast.makeText(ctx, "Clipboard is empty", Toast.LENGTH_SHORT).show() else link = t
                    }, height = 48.dp)
                    GradientButton(if (loading) "Reading…" else "Get songs", { fetch(link) }, Modifier.weight(1f), enabled = !loading && link.isNotBlank(), height = 48.dp)
                    if (loading) CircularProgressIndicator(Modifier.size(26.dp), color = Palette.cyan, strokeWidth = 3.dp)
                }
                error?.let { Text(it, style = Lf.small, color = Palette.red, modifier = Modifier.padding(top = Lf.s)) }
            }
        }
        val l = list
        if (l != null) {
            item {
                Spacer(Modifier.height(Lf.l))
                GlassCard(Modifier.fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        SongArt("spotify:" + l.name, 64.dp)
                        Spacer(Modifier.width(Lf.m))
                        Column(Modifier.weight(1f)) {
                            Text(l.kind.name, style = Lf.overline, color = Palette.cyan)
                            Text(l.name, style = Lf.title, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            Text(
                                "${if (l.owner.isNotBlank()) "${l.owner}  ·  " else ""}${l.tracks.size} songs",
                                style = Lf.small, color = Palette.dim,
                            )
                        }
                    }
                    if (l.kind == SpotifyKind.PLAYLIST && l.tracks.size >= 100) {
                        Text("Spotify's public page lists only the first 100 songs of a playlist.", style = Lf.small, color = Palette.amber, modifier = Modifier.padding(top = Lf.s))
                    }
                    Spacer(Modifier.height(Lf.m))
                    if (pool == null) {
                        Row(horizontalArrangement = Arrangement.spacedBy(Lf.s)) {
                            GradientButton(if (scanning) "Searching…" else "Find on my phone", {
                                if (ContextCompat.checkSelfPermission(ctx, audioPermission) == PackageManager.PERMISSION_GRANTED) scanStore()
                                else permLauncher.launch(audioPermission)
                            }, Modifier.weight(1f), enabled = !scanning, height = 48.dp)
                            GhostButton("Pick a folder", { treeLauncher.launch(null) }, enabled = !scanning, height = 48.dp)
                        }
                    } else {
                        val found = matches.count { it != null }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("$found", style = Lf.number.copy(fontSize = Lf.title.fontSize), color = Palette.mint)
                            Text(" of ${l.tracks.size} found", style = Lf.headline)
                        }
                        Text("${pool!!.size} files checked. Tap a song to change its match.", style = Lf.small, color = Palette.dim)
                    }
                }
                SectionTitle("Songs")
            }
            itemsIndexed(l.tracks) { i, t ->
                val m = matches.getOrNull(i)
                GlassCard(
                    Modifier.fillMaxWidth().padding(vertical = 4.dp),
                    onClick = if (pool != null) ({ editing = i }) else null,
                    padding = PaddingValues(Lf.m),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(t.title, style = Lf.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(t.artistLine, style = Lf.small, color = Palette.dim, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            if (pool != null && m != null && m.audio.librarySongId == null) {
                                Text("→ ${m.audio.fileName}", style = Lf.small, color = Palette.faint, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                        if (pool != null) {
                            Spacer(Modifier.width(Lf.s))
                            when {
                                m == null -> Pill("Not found", Palette.red)
                                m.audio.librarySongId != null -> Pill("In Lanefall", Palette.cyan)
                                m.score >= LocalMatcher.CONFIDENT -> Pill("${(m.score * 100).toInt()}% match", Palette.mint)
                                else -> Pill("${(m.score * 100).toInt()}% match", Palette.amber)
                            }
                        }
                    }
                }
            }
            if (pool != null) item {
                val chosen = l.tracks.indices.mapNotNull { i -> matches.getOrNull(i)?.let { l.tracks[i] to it.audio } }
                Spacer(Modifier.height(10.dp))
                if (l.kind != SpotifyKind.TRACK) Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(makePlaylist, { makePlaylist = it })
                    Text("Make a playlist called \"${l.name}\"", style = Lf.body)
                }
                Spacer(Modifier.height(Lf.s))
                GradientButton(
                    if (importing) "Importing…" else "Import ${chosen.size} songs",
                    {
                        importing = true
                        repo.importSpotify(chosen, if (makePlaylist && l.kind != SpotifyKind.TRACK) l.name else null) { n ->
                            android.os.Handler(android.os.Looper.getMainLooper()).post {
                                importing = false
                                Toast.makeText(ctx, "Added $n songs" + if (makePlaylist) " and the playlist" else "", Toast.LENGTH_LONG).show()
                            }
                        }
                        Toast.makeText(ctx, "Importing… progress shows on the Songs tab", Toast.LENGTH_SHORT).show()
                    },
                    Modifier.fillMaxWidth(),
                    icon = LfIcons.Import,
                    enabled = chosen.isNotEmpty() && !importing,
                    height = 54.dp,
                )
                Spacer(Modifier.height(30.dp))
            }
        }
    }

    val l = list
    val p = pool
    if (editing >= 0 && l != null && p != null && editing < l.tracks.size) {
        val i = editing
        val t = l.tracks[i]
        val options = remember(i, p) { LocalMatcher.candidates(t, p, limit = 6, floor = 0.3) }
        AlertDialog(
            onDismissRequest = { editing = -1 },
            title = { Text(t.title, style = Lf.title, maxLines = 2, overflow = TextOverflow.Ellipsis) },
            text = {
                Column {
                    Text(t.artistLine, color = Palette.dim, fontSize = 13.sp)
                    Spacer(Modifier.height(8.dp))
                    if (options.isEmpty()) Text("No similar files found.", color = Palette.dim)
                    for (o in options) {
                        Text(
                            "${(o.score * 100).toInt()}%  ${if (o.audio.librarySongId != null) "In Lanefall: ${o.audio.title}" else o.audio.fileName}",
                            Modifier.fillMaxWidth().clickable { if (i < matches.size) matches[i] = o; editing = -1 }.padding(vertical = 9.dp),
                            maxLines = 2, overflow = TextOverflow.Ellipsis, fontSize = 14.sp,
                        )
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { pickingFor = i; editing = -1; fileLauncher.launch(AUDIO_MIME) }) { Text("Pick a file…") }
            },
            dismissButton = {
                TextButton(onClick = { if (i < matches.size) matches[i] = null; editing = -1 }) { Text("Don't import") }
            },
            containerColor = Palette.panel,
            shape = Lf.dialogShape,
        )
    }
}
