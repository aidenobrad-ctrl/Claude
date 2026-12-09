package com.lanefall.game.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.SliderColors
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.withFrameMillis
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.lanefall.game.core.Difficulty
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlinx.coroutines.delay

// ---------------------------------------------------------------------------- backdrop

/**
 * The menus' backdrop: a night-sky gradient, two slow-drifting coloured glows
 * and three faint lane lines, a quiet echo of the game board.
 */
@Composable
fun LanefallBackdrop(modifier: Modifier = Modifier) {
    // The glows drift back and forth over 14 s. That is slow enough to update 10 times a second instead of
    // every frame, which saves redrawing the whole screen 60-120 times a second on the menus. Frame-based
    // waiting pauses it while the app is in the background, and it stays still if the phone's animations
    // are turned off.
    val context = LocalContext.current
    var drift by remember { mutableFloatStateOf(0.5f) }
    LaunchedEffect(Unit) {
        val scale = android.provider.Settings.Global.getFloat(context.contentResolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 1f)
        if (scale == 0f) return@LaunchedEffect
        val start = withFrameMillis { it }
        while (true) {
            val p = ((withFrameMillis { it } - start) % 28_000L) / 14_000f
            val tri = if (p <= 1f) p else 2f - p
            drift = tri * tri * (3f - 2f * tri)
            delay(100)
        }
    }
    Canvas(modifier.fillMaxSize().background(Palette.backdrop)) {
        val w = size.width
        val h = size.height
        glow(Palette.cyan.copy(alpha = 0.16f), Offset(w * (0.1f + 0.15f * drift), h * 0.12f), w * 0.75f)
        glow(Palette.pink.copy(alpha = 0.13f), Offset(w * (0.95f - 0.2f * drift), h * (0.78f + 0.05f * drift)), w * 0.85f)
        glow(Palette.violet.copy(alpha = 0.10f), Offset(w * 0.5f, h * 0.45f), w * 0.6f)
        for (k in 1..3) {
            drawLine(Color.White.copy(alpha = 0.035f), Offset(w * k / 4f, 0f), Offset(w * k / 4f, h), strokeWidth = 1.dp.toPx())
        }
    }
}

private fun DrawScope.glow(color: Color, center: Offset, radius: Float) {
    drawCircle(Brush.radialGradient(listOf(color, Color.Transparent), center, radius), radius, center)
}

// ---------------------------------------------------------------------------- surfaces

/** A frosted-glass card with a hairline edge. Pressable when [onClick] is given. */
@Composable
fun GlassCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    padding: PaddingValues = PaddingValues(Lf.l),
    highlight: Color? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.975f else 1f, spring(stiffness = 900f), label = "press")
    Column(
        modifier
            .scale(scale)
            .clip(Lf.cardShape)
            .background(if (highlight != null) highlight.copy(alpha = 0.14f) else Palette.card)
            .border(BorderStroke(1.dp, highlight?.copy(alpha = 0.55f) ?: Palette.stroke), Lf.cardShape)
            .then(if (onClick != null) Modifier.clickable(source, null, onClick = onClick) else Modifier)
            .padding(padding),
        content = content,
    )
}

/** Screen title: an overline, a large title and an optional line under it. */
@Composable
fun ScreenHeader(title: String, subtitle: String? = null, overline: String? = null, trailing: @Composable (() -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().padding(top = Lf.xl, bottom = Lf.m), verticalAlignment = Alignment.Bottom) {
        Column(Modifier.weight(1f)) {
            if (overline != null) Text(overline.uppercase(), style = Lf.overline, color = Palette.cyan)
            Text(title, style = Lf.display.copy(brush = Brush.linearGradient(listOf(Color.White, Palette.dim))))
            if (subtitle != null) Text(subtitle, style = Lf.small, color = Palette.dim, modifier = Modifier.padding(top = 2.dp))
        }
        trailing?.invoke()
    }
}

/** Small uppercase heading over a group of items. */
@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier, action: String? = null, onAction: (() -> Unit)? = null) {
    Row(modifier.fillMaxWidth().padding(top = Lf.l, bottom = Lf.s), verticalAlignment = Alignment.CenterVertically) {
        Text(text.uppercase(), style = Lf.overline, color = Palette.faint, modifier = Modifier.weight(1f))
        if (action != null && onAction != null) {
            Text(action, style = Lf.label, color = Palette.cyan, modifier = Modifier.clip(CircleShape).clickable(onClick = onAction).padding(horizontal = 8.dp, vertical = 4.dp))
        }
    }
}

/** A friendly empty state: an icon in a glass circle, a title and a hint. */
@Composable
fun EmptyNote(text: String, title: String? = null, icon: ImageVector? = null) {
    Column(Modifier.fillMaxWidth().padding(vertical = Lf.xxl, horizontal = Lf.xl), horizontalAlignment = Alignment.CenterHorizontally) {
        if (icon != null) {
            Box(Modifier.size(64.dp).clip(CircleShape).background(Palette.card).border(1.dp, Palette.stroke, CircleShape), contentAlignment = Alignment.Center) {
                Icon(icon, null, tint = Palette.cyan, modifier = Modifier.size(28.dp))
            }
            Spacer(Modifier.height(Lf.m))
        }
        if (title != null) Text(title, style = Lf.headline, textAlign = TextAlign.Center)
        Text(text, style = Lf.small, color = Palette.dim, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp))
    }
}

// ---------------------------------------------------------------------------- buttons

/** The main action: a pill in the brand gradient that dips when pressed. */
@Composable
fun GradientButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    enabled: Boolean = true,
    brush: Brush = Palette.brand,
    height: Dp = 52.dp,
) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.96f else 1f, spring(stiffness = 900f), label = "press")
    Row(
        modifier
            .height(height)
            .scale(scale)
            .clip(CircleShape)
            .background(if (enabled) brush else Brush.linearGradient(listOf(Palette.cardHigh, Palette.cardHigh)))
            .clickable(source, null, enabled = enabled, onClick = onClick)
            .padding(horizontal = 22.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        val color = if (enabled) Palette.onBrand else Palette.faint
        if (icon != null) {
            Icon(icon, null, tint = color, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(8.dp))
        }
        Text(text, style = Lf.headline, color = color, maxLines = 1)
    }
}

/** A secondary action: a glass pill. */
@Composable
fun GhostButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    color: Color = Palette.text,
    enabled: Boolean = true,
    height: Dp = 44.dp,
) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.96f else 1f, spring(stiffness = 900f), label = "press")
    Row(
        modifier
            .height(height)
            .scale(scale)
            .clip(CircleShape)
            .background(if (pressed) Palette.cardHigh else Palette.card)
            .border(1.dp, Palette.stroke, CircleShape)
            .clickable(source, null, enabled = enabled, onClick = onClick)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        val c = if (enabled) color else Palette.faint
        if (icon != null) {
            Icon(icon, null, tint = c, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(6.dp))
        }
        Text(text, style = Lf.label, color = c, maxLines = 1)
    }
}

/** A round icon button: the brand gradient when [primary], glass otherwise. */
@Composable
fun RoundButton(icon: ImageVector, description: String, onClick: () -> Unit, primary: Boolean = false, size: Dp = 44.dp, tint: Color? = null) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.9f else 1f, spring(stiffness = 900f), label = "press")
    Box(
        Modifier
            .size(size)
            .scale(scale)
            .clip(CircleShape)
            .then(if (primary) Modifier.background(Palette.brand) else Modifier.background(Palette.card).border(1.dp, Palette.stroke, CircleShape))
            .clickable(source, null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, description, tint = tint ?: if (primary) Palette.onBrand else Palette.text, modifier = Modifier.size(size * 0.48f))
    }
}

// ---------------------------------------------------------------------------- inputs

@Composable
fun LfTextField(value: String, onChange: (String) -> Unit, placeholder: String, modifier: Modifier = Modifier, leading: ImageVector? = null) {
    OutlinedTextField(
        value, onChange, modifier.fillMaxWidth(),
        placeholder = { Text(placeholder, color = Palette.faint) },
        leadingIcon = leading?.let { { Icon(it, null, tint = Palette.faint) } },
        singleLine = true,
        shape = Lf.controlShape,
        colors = OutlinedTextFieldDefaults.colors(
            focusedContainerColor = Palette.card,
            unfocusedContainerColor = Palette.card,
            focusedBorderColor = Palette.cyan,
            unfocusedBorderColor = Palette.stroke,
            cursorColor = Palette.cyan,
        ),
    )
}

@Composable
fun LfSwitch(checked: Boolean, onChange: (Boolean) -> Unit) {
    Switch(
        checked, onChange,
        colors = SwitchDefaults.colors(
            checkedThumbColor = Palette.onBrand,
            checkedTrackColor = Palette.cyan,
            checkedBorderColor = Palette.cyan,
            uncheckedThumbColor = Palette.dim,
            uncheckedTrackColor = Palette.card,
            uncheckedBorderColor = Palette.stroke,
        ),
    )
}

@Composable
fun lfSliderColors(): SliderColors = SliderDefaults.colors(
    thumbColor = Color.White,
    activeTrackColor = Palette.cyan,
    inactiveTrackColor = Palette.cardHigh,
    activeTickColor = Color.Transparent,
    inactiveTickColor = Color.Transparent,
)

@Composable
fun LfProgress(progress: Float?, color: Color = Palette.cyan, modifier: Modifier = Modifier) {
    val m = modifier.fillMaxWidth().height(6.dp).clip(CircleShape)
    if (progress == null) LinearProgressIndicator(m, color = color, trackColor = Palette.card)
    else LinearProgressIndicator({ progress }, m, color = color, trackColor = Palette.card, gapSize = 0.dp, drawStopIndicator = {})
}

/** A small rounded tag, tinted with [color]. */
@Composable
fun Pill(text: String, color: Color = Palette.dim, modifier: Modifier = Modifier) {
    Text(
        text,
        modifier.clip(CircleShape).background(color.copy(alpha = 0.16f)).padding(horizontal = 9.dp, vertical = 3.dp),
        style = Lf.overline.copy(fontSize = 10.sp, letterSpacing = 0.8.sp),
        color = color,
        maxLines = 1,
    )
}

// ---------------------------------------------------------------------------- difficulty

fun diffColor(d: Difficulty): Color = when (d) {
    Difficulty.EASY -> Palette.mint
    Difficulty.NORMAL -> Palette.cyan
    Difficulty.HARD -> Palette.amber
    Difficulty.EXPERT -> Palette.pink
}

/** How fast tiles fall on each difficulty, for the selector's second line. */
fun diffHint(d: Difficulty): String = when (d) {
    Difficulty.EASY -> "Relaxed"
    Difficulty.NORMAL -> "Steady"
    Difficulty.HARD -> "Fast"
    Difficulty.EXPERT -> "Blazing"
}

/** A glass track with a coloured indicator that slides to the chosen difficulty. */
@Composable
fun DifficultyPicker(selected: Difficulty, onPick: (Difficulty) -> Unit, modifier: Modifier = Modifier) {
    val count = Difficulty.entries.size
    BoxWithConstraints(
        modifier.fillMaxWidth().height(56.dp).clip(Lf.controlShape).background(Palette.card).border(1.dp, Palette.stroke, Lf.controlShape).padding(4.dp),
    ) {
        val segment = maxWidth / count
        val x by animateDpAsState(segment * selected.ordinal, spring(dampingRatio = 0.75f, stiffness = 500f), label = "indicator")
        val color by animateColorAsState(diffColor(selected), tween(250), label = "indicatorColor")
        Box(
            Modifier.offset(x = x).width(segment).fillMaxHeight().clip(RoundedCornerShape(12.dp))
                .background(Brush.verticalGradient(listOf(color.copy(alpha = 0.34f), color.copy(alpha = 0.16f))))
                .border(1.dp, color.copy(alpha = 0.6f), RoundedCornerShape(12.dp)),
        )
        Row(Modifier.fillMaxSize()) {
            for (d in Difficulty.entries) {
                val on = d == selected
                Column(
                    Modifier.weight(1f).fillMaxHeight().clip(RoundedCornerShape(12.dp)).clickable { onPick(d) },
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    Text(d.label, style = Lf.label, color = if (on) Color.White else Palette.dim, fontWeight = if (on) FontWeight.ExtraBold else FontWeight.SemiBold)
                    Text(diffHint(d).uppercase(), style = Lf.overline.copy(fontSize = 9.sp, letterSpacing = 1.sp), color = if (on) diffColor(d) else Palette.faint)
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------- artwork

private val artPairs = listOf(
    Color(0xFF6CF3FF) to Color(0xFF8C6CFF),
    Color(0xFFFF5FD2) to Color(0xFFFFC15E),
    Color(0xFF8C6CFF) to Color(0xFFFF5FD2),
    Color(0xFF7CF2A6) to Color(0xFF3A8BFF),
    Color(0xFFFFC15E) to Color(0xFFFF6B6B),
    Color(0xFF3A8BFF) to Color(0xFF6CF3FF),
    Color(0xFFFF6B9E) to Color(0xFF8C6CFF),
)

/** Spreads similar strings' hash codes apart (MurmurHash3's finaliser), so songs with alike ids get different art. */
private fun mixHash(x: Int): Int {
    var h = x
    h = h xor (h ushr 16)
    h *= -0x7a143595
    h = h xor (h ushr 13)
    h *= -0x3d4d51cb
    return h xor (h ushr 16)
}

/** Artwork for a song: a tiny game board in the song's own colours, the same every time. */
@Composable
fun SongArt(seed: String, size: Dp, modifier: Modifier = Modifier, corner: Dp = 14.dp) {
    val h = mixHash(seed.hashCode())
    val (a, b) = artPairs[Math.floorMod(h, artPairs.size)]
    Canvas(modifier.size(size).clip(RoundedCornerShape(corner))) {
        val w = this.size.width
        val ht = this.size.height
        drawRect(Brush.linearGradient(listOf(a, b), Offset.Zero, Offset(w, ht)))
        for (k in 1..3) drawLine(Color.White.copy(alpha = 0.22f), Offset(w * k / 4f, 0f), Offset(w * k / 4f, ht), 1.dp.toPx())
        val lw = w / 4f
        val th = ht * 0.3f
        for (k in 0 until 3) {
            val lane = Math.floorMod(h shr (k * 4 + 3), 4)
            val y = ht * (k * 0.36f - 0.1f) + ((h shr (k * 5)) and 7) * ht * 0.015f
            drawRoundRect(Color(0xE60B0C18), Offset(lane * lw + 1.5f, y), Size(lw - 3f, th), CornerRadius(3.dp.toPx()))
        }
        drawLine(Color.White.copy(alpha = 0.55f), Offset(0f, ht * 0.8f), Offset(w, ht * 0.8f), 1.5f.dp.toPx())
        drawRect(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.18f), Color.Transparent), 0f, ht * 0.5f))
    }
}

/** Up to four songs' artwork in a 2×2 grid, for a playlist. */
@Composable
fun MosaicArt(seeds: List<String>, size: Dp, fallback: String) {
    if (seeds.size < 2) {
        SongArt(seeds.firstOrNull() ?: fallback, size)
        return
    }
    // Two or three songs: the playlist's own pattern fills the spare squares.
    val cells = (seeds + listOf("$fallback#1", "$fallback#2")).take(4)
    Column(Modifier.size(size).clip(RoundedCornerShape(14.dp))) {
        for (r in 0 until 2) Row {
            for (c in 0 until 2) SongArt(cells[r * 2 + c], size / 2, corner = 0.dp)
        }
    }
}

// ---------------------------------------------------------------------------- stars

/** Three drawn stars (gold when earned) and any crowns. */
@Composable
fun StarRow(stars: Int, crowns: Int = 0, size: Dp = 14.dp, gap: Dp = 2.dp) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(gap)) {
        for (i in 0 until 3) StarIcon(i < stars, size)
        if (crowns > 0) {
            Spacer(Modifier.width(4.dp))
            Text("♛$crowns", color = Palette.gold, fontSize = (size.value * 0.95f).sp, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
fun StarIcon(on: Boolean, size: Dp, modifier: Modifier = Modifier) {
    Canvas(modifier.size(size)) {
        val r = this.size.minDimension / 2
        val c = center
        val p = Path()
        for (k in 0 until 10) {
            val rr = if (k % 2 == 0) r else r * 0.46f
            val a = -PI / 2 + k * PI / 5
            val x = c.x + (rr * cos(a)).toFloat()
            val y = c.y + (rr * sin(a)).toFloat()
            if (k == 0) p.moveTo(x, y) else p.lineTo(x, y)
        }
        p.close()
        if (on) drawPath(p, Palette.reward) else drawPath(p, Palette.faint.copy(alpha = 0.55f), style = Stroke(1.3f.dp.toPx(), cap = StrokeCap.Round))
    }
}

// ---------------------------------------------------------------------------- text helpers

fun stars(n: Int, crowns: Int = 0): String =
    "★".repeat(n.coerceIn(0, 3)) + "☆".repeat(3 - n.coerceIn(0, 3)) + if (crowns > 0) " ♛$crowns" else ""

fun formatTime(sec: Double): String {
    val s = sec.toInt()
    return "%d:%02d".format(s / 60, s % 60)
}

@Composable
fun SongTitle(title: String, sub: String, modifier: Modifier = Modifier, style: TextStyle = Lf.headline) {
    Column(modifier) {
        Text(title, style = style, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (sub.isNotEmpty()) Text(sub, style = Lf.small, color = Palette.dim, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

// ---------------------------------------------------------------------------- dialogs

@Composable
fun NameDialog(title: String, initial: String, confirm: String, onDone: (String?) -> Unit) {
    var text by remember { mutableStateOf(initial) }
    AlertDialog(
        onDismissRequest = { onDone(null) },
        title = { Text(title, style = Lf.title) },
        text = { LfTextField(text, { text = it }, "Name") },
        confirmButton = { GradientButton(confirm, { onDone(text) }, height = 44.dp, enabled = text.isNotBlank()) },
        dismissButton = { TextButton(onClick = { onDone(null) }) { Text("Cancel", color = Palette.dim) } },
        containerColor = Palette.panel,
        shape = Lf.dialogShape,
    )
}

@Composable
fun ConfirmDialog(title: String, body: String, confirm: String, onResult: (Boolean) -> Unit) {
    AlertDialog(
        onDismissRequest = { onResult(false) },
        title = { Text(title, style = Lf.title) },
        text = { Text(body, style = Lf.body, color = Palette.dim) },
        confirmButton = { GradientButton(confirm, { onResult(true) }, brush = Palette.danger, height = 44.dp) },
        dismissButton = { TextButton(onClick = { onResult(false) }) { Text("Cancel", color = Palette.dim) } },
        containerColor = Palette.panel,
        shape = Lf.dialogShape,
    )
}
