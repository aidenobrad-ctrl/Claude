package com.lanefall.game.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.lanefall.game.core.Difficulty

@Composable
fun DifficultyPicker(selected: Difficulty, onPick: (Difficulty) -> Unit, modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        for (d in Difficulty.entries) {
            val on = d == selected
            val color = diffColor(d)
            Text(
                d.label,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (on) color.copy(alpha = 0.22f) else Palette.panel)
                    .clickable { onPick(d) }
                    .padding(vertical = 9.dp),
                color = if (on) color else Palette.dim,
                fontWeight = if (on) FontWeight.Bold else FontWeight.Normal,
                textAlign = TextAlign.Center,
                fontSize = 14.sp,
            )
        }
    }
}

fun diffColor(d: Difficulty): Color = when (d) {
    Difficulty.EASY -> Color(0xFF7CF2A6)
    Difficulty.NORMAL -> Palette.cyan
    Difficulty.HARD -> Palette.amber
    Difficulty.EXPERT -> Palette.pink
}

fun stars(n: Int, crowns: Int = 0): String =
    "★".repeat(n.coerceIn(0, 3)) + "☆".repeat(3 - n.coerceIn(0, 3)) + if (crowns > 0) " ♛$crowns" else ""

fun formatTime(sec: Double): String {
    val s = sec.toInt()
    return "%d:%02d".format(s / 60, s % 60)
}

@Composable
fun NameDialog(title: String, initial: String, confirm: String, onDone: (String?) -> Unit) {
    var text by remember { mutableStateOf(initial) }
    AlertDialog(
        onDismissRequest = { onDone(null) },
        title = { Text(title) },
        text = { OutlinedTextField(text, { text = it }, singleLine = true, modifier = Modifier.fillMaxWidth()) },
        confirmButton = { TextButton(onClick = { onDone(text) }) { Text(confirm) } },
        dismissButton = { TextButton(onClick = { onDone(null) }) { Text("Cancel") } },
        containerColor = Palette.panel,
    )
}

@Composable
fun ConfirmDialog(title: String, body: String, confirm: String, onResult: (Boolean) -> Unit) {
    AlertDialog(
        onDismissRequest = { onResult(false) },
        title = { Text(title) },
        text = { Text(body) },
        confirmButton = { TextButton(onClick = { onResult(true) }) { Text(confirm, color = Palette.red) } },
        dismissButton = { TextButton(onClick = { onResult(false) }) { Text("Cancel") } },
        containerColor = Palette.panel,
    )
}

@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier = modifier.padding(top = 14.dp, bottom = 6.dp), color = Palette.dim, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
}

@Composable
fun EmptyNote(text: String) {
    Column(Modifier.fillMaxWidth().padding(32.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(text, color = Palette.dim, textAlign = TextAlign.Center)
    }
}
