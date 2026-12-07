package com.lanefall.game.spotify

import android.content.ContentUris
import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.util.Log

/** Lists audio files on the phone for matching. Reads metadata only. */
object MediaScanner {
    private val AUDIO_EXT = setOf("mp3", "wav", "ogg", "oga", "opus", "m4a", "mp4", "aac", "flac")

    /** Uses MediaStore (needs the audio permission). */
    fun scanMediaStore(ctx: Context): List<LocalAudio> {
        val out = ArrayList<LocalAudio>()
        val uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val proj = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.DISPLAY_NAME,
            MediaStore.Audio.Media.DURATION,
        )
        try {
            ctx.contentResolver.query(uri, proj, "${MediaStore.Audio.Media.DURATION} >= ?", arrayOf("15000"), null)?.use { c ->
                while (c.moveToNext()) {
                    val id = c.getLong(0)
                    val name = c.getString(3) ?: continue
                    if (name.substringAfterLast('.', "").lowercase() !in AUDIO_EXT) continue
                    val content = ContentUris.withAppendedId(uri, id)
                    out.add(
                        LocalAudio(
                            key = content.toString(),
                            title = c.getString(1) ?: "",
                            artist = c.getString(2) ?: "",
                            fileName = name,
                            durationMs = c.getLong(4),
                            uri = content.toString(),
                        ),
                    )
                }
            }
        } catch (e: Exception) {
            Log.e("Lanefall", "MediaStore scan", e)
        }
        return out
    }

    /** Walks a folder picked with the system folder picker (no permission needed). */
    fun scanTree(ctx: Context, tree: Uri, limit: Int = 5000): List<LocalAudio> {
        val out = ArrayList<LocalAudio>()
        val stack = ArrayDeque<String>()
        stack.add(DocumentsContract.getTreeDocumentId(tree))
        val proj = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        while (stack.isNotEmpty() && out.size < limit) {
            val parent = stack.removeLast()
            val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parent)
            try {
                ctx.contentResolver.query(children, proj, null, null, null)?.use { c ->
                    while (c.moveToNext()) {
                        val docId = c.getString(0)
                        val name = c.getString(1) ?: continue
                        val mime = c.getString(2) ?: ""
                        if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                            stack.add(docId)
                        } else if (name.substringAfterLast('.', "").lowercase() in AUDIO_EXT) {
                            val u = DocumentsContract.buildDocumentUriUsingTree(tree, docId)
                            out.add(LocalAudio(u.toString(), "", "", name, 0, u.toString()))
                        }
                    }
                }
            } catch (e: Exception) {
                Log.e("Lanefall", "folder scan", e)
            }
        }
        return out
    }
}
