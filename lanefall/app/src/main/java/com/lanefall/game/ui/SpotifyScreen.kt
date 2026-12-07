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
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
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

    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        item {
            Text("Spotify", Modifier.padding(top = 18.dp), fontSize = 28.sp, fontWeight = FontWeight.Black, color = Palette.cyan)
            Text(
                "Paste a track, album or playlist link. Lanefall reads only the song titles and artists, then finds " +
                    "those songs among the audio files on your phone. Nothing is downloaded or recorded from Spotify.",
                color = Palette.dim, fontSize = 13.sp,
            )
            Spacer(Modifier.height(10.dp))
            OutlinedTextField(
                link, { link = it }, Modifier.fillMaxWidth(),
                placeholder = { Text("https://open.spotify.com/playlist/…") }, singleLine = true,
            )
            Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilledTonalButton(onClick = {
                    val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    val t = cm.primaryClip?.getItemAt(0)?.coerceToText(ctx)?.toString()
                    if (t.isNullOrBlank()) Toast.makeText(ctx, "Clipboard is empty", Toast.LENGTH_SHORT).show() else link = t
                }) { Text("Paste") }
                Button(
                    onClick = { fetch(link) }, enabled = !loading && link.isNotBlank(),
                    colors = ButtonDefaults.buttonColors(containerColor = Palette.cyan, contentColor = Color(0xFF00202A)),
                ) { Text(if (loading) "Reading…" else "Get songs") }
                if (loading) CircularProgressIndicator(Modifier.padding(start = 4.dp).height(28.dp).width(28.dp), strokeWidth = 3.dp)
            }
            error?.let { Text(it, color = Palette.red, fontSize = 13.sp, modifier = Modifier.padding(top = 8.dp)) }
        }
        val l = list
        if (l != null) {
            item {
                Spacer(Modifier.height(14.dp))
                Text(l.name, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                Text(
                    "${l.kind.name.lowercase().replaceFirstChar { it.uppercase() }}${if (l.owner.isNotBlank()) " · ${l.owner}" else ""} · ${l.tracks.size} songs",
                    color = Palette.dim, fontSize = 13.sp,
                )
                if (l.kind == SpotifyKind.PLAYLIST && l.tracks.size >= 100) {
                    Text("Spotify's public page lists only the first 100 songs of a playlist.", color = Palette.amber, fontSize = 12.sp)
                }
                Spacer(Modifier.height(8.dp))
                if (pool == null) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(onClick = {
                            if (ContextCompat.checkSelfPermission(ctx, audioPermission) == PackageManager.PERMISSION_GRANTED) scanStore()
                            else permLauncher.launch(audioPermission)
                        }, enabled = !scanning) { Text(if (scanning) "Searching…" else "Find on my phone") }
                        FilledTonalButton(onClick = { treeLauncher.launch(null) }, enabled = !scanning) { Text("Pick a folder") }
                    }
                } else {
                    val found = matches.count { it != null }
                    Text("Found $found of ${l.tracks.size} on this phone (${pool!!.size} files checked). Tap a song to change its match.", color = Palette.dim, fontSize = 13.sp)
                }
            }
            itemsIndexed(l.tracks) { i, t ->
                val m = matches.getOrNull(i)
                Row(
                    Modifier.fillMaxWidth().padding(vertical = 3.dp).clip(RoundedCornerShape(12.dp)).background(Palette.panel)
                        .clickable(enabled = pool != null) { editing = i }.padding(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(t.title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                        Text(t.artistLine, color = Palette.dim, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 12.sp)
                        if (pool != null) {
                            val (label, color) = when {
                                m == null -> "Not found on this phone" to Palette.red
                                m.audio.librarySongId != null -> "Already in Lanefall" to Palette.cyan
                                else -> "→ ${m.audio.fileName}" to if (m.score >= LocalMatcher.CONFIDENT) Palette.cyan else Palette.amber
                            }
                            Text(label, color = color, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                    if (m != null && m.audio.librarySongId == null) {
                        Text("${(m.score * 100).toInt()}%", color = Palette.dim, fontSize = 11.sp)
                    }
                }
            }
            if (pool != null) item {
                val chosen = l.tracks.indices.mapNotNull { i -> matches.getOrNull(i)?.let { l.tracks[i] to it.audio } }
                Spacer(Modifier.height(10.dp))
                if (l.kind != SpotifyKind.TRACK) Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(makePlaylist, { makePlaylist = it })
                    Text("Make a playlist called \"${l.name}\"")
                }
                Button(
                    onClick = {
                        importing = true
                        repo.importSpotify(chosen, if (makePlaylist && l.kind != SpotifyKind.TRACK) l.name else null) { n ->
                            android.os.Handler(android.os.Looper.getMainLooper()).post {
                                importing = false
                                Toast.makeText(ctx, "Added $n songs" + if (makePlaylist) " and the playlist" else "", Toast.LENGTH_LONG).show()
                            }
                        }
                        Toast.makeText(ctx, "Importing… progress shows on the Songs tab", Toast.LENGTH_SHORT).show()
                    },
                    enabled = chosen.isNotEmpty() && !importing,
                    modifier = Modifier.fillMaxWidth().height(50.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Palette.cyan, contentColor = Color(0xFF00202A)),
                ) { Text(if (importing) "Importing…" else "Import ${chosen.size} songs", fontWeight = FontWeight.Bold) }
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
            title = { Text(t.title, maxLines = 2, overflow = TextOverflow.Ellipsis) },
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
        )
    }
}
