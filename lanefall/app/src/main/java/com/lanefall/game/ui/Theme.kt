package com.lanefall.game.ui

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * Lanefall's design language: a deep night-sky backdrop, frosted-glass
 * surfaces with a hairline edge, one bright brand gradient (cyan into violet)
 * for the main action on each screen, gold for rewards, and a type scale
 * built on heavy numbers and short, letter-spaced labels. Every song gets
 * its own artwork drawn as a tiny game board.
 */
object Palette {
    val night = Color(0xFF0A0B22)
    val ink = Color(0xFF07081A)
    /** Dialogs and sheets. */
    val panel = Color(0xFF171B44)
    val panelHigh = Color(0xFF222861)
    val cyan = Color(0xFF6CF3FF)
    val violet = Color(0xFF8C6CFF)
    val pink = Color(0xFFFF5FD2)
    val amber = Color(0xFFFFC15E)
    val gold = Color(0xFFFFD660)
    val mint = Color(0xFF7CF2A6)
    val red = Color(0xFFFF4D6A)
    val text = Color(0xFFF1F2FF)
    val dim = Color(0xFFB4BBE8)
    val faint = Color(0xFF7D84B6)
    /** Frosted glass on the backdrop, and its hairline edge. */
    val card = Color(0x17FFFFFF)
    val cardHigh = Color(0x24FFFFFF)
    val stroke = Color(0x1FFFFFFF)
    val bar = Color(0xE6101235)
    /** Text on the bright brand gradient. */
    val onBrand = Color(0xFF0B0C2A)

    /** The one bright gradient, for the main action on a screen. */
    val brand = Brush.linearGradient(listOf(cyan, violet))
    /** Rewards: stars, bests, cleared songs. */
    val reward = Brush.linearGradient(listOf(gold, Color(0xFFFF9A5E)))
    /** Mistakes and destructive actions. */
    val danger = Brush.linearGradient(listOf(red, pink))
    /** The menus' backdrop: midnight into indigo into plum. */
    val backdrop = Brush.verticalGradient(listOf(Color(0xFF0E0F34), Color(0xFF231F66), Color(0xFF4A2370)))
}

/** Spacing, corner and type tokens. */
object Lf {
    val xs = 4.dp
    val s = 8.dp
    val m = 12.dp
    val l = 16.dp
    val xl = 24.dp
    val xxl = 32.dp

    val cardShape = RoundedCornerShape(22.dp)
    val controlShape = RoundedCornerShape(16.dp)
    val sheetShape = RoundedCornerShape(topStart = 30.dp, topEnd = 30.dp)
    val dialogShape = RoundedCornerShape(28.dp)

    val display = TextStyle(fontSize = 34.sp, fontWeight = FontWeight.Black, letterSpacing = (-0.6).sp, lineHeight = 38.sp)
    val title = TextStyle(fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = (-0.2).sp, lineHeight = 27.sp)
    val headline = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.Bold, lineHeight = 21.sp)
    val body = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.Normal, lineHeight = 21.sp)
    val small = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.Normal, lineHeight = 18.sp)
    val label = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.2.sp)
    /** Short uppercase labels above sections and stats. */
    val overline = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.6.sp)
    /** Big numbers: scores, combos, offsets. */
    val number = TextStyle(fontWeight = FontWeight.Black, fontFeatureSettings = "tnum", letterSpacing = (-0.5).sp)
}

private val scheme = darkColorScheme(
    primary = Palette.cyan,
    onPrimary = Palette.onBrand,
    primaryContainer = Palette.panelHigh,
    onPrimaryContainer = Palette.text,
    secondary = Palette.violet,
    onSecondary = Color.White,
    secondaryContainer = Palette.panelHigh,
    onSecondaryContainer = Palette.text,
    tertiary = Palette.pink,
    background = Palette.night,
    onBackground = Palette.text,
    surface = Palette.panel,
    onSurface = Palette.text,
    surfaceVariant = Palette.panelHigh,
    onSurfaceVariant = Palette.dim,
    surfaceContainer = Palette.panel,
    surfaceContainerHigh = Palette.panelHigh,
    surfaceContainerHighest = Palette.panelHigh,
    surfaceContainerLow = Palette.panel,
    surfaceContainerLowest = Palette.ink,
    outline = Palette.faint,
    outlineVariant = Palette.stroke,
    error = Palette.red,
)

private val typography = Typography(
    displaySmall = Lf.display,
    headlineSmall = Lf.title,
    titleLarge = Lf.title,
    titleMedium = Lf.headline,
    titleSmall = Lf.label,
    bodyLarge = Lf.body,
    bodyMedium = Lf.small,
    bodySmall = Lf.small.copy(fontSize = 12.sp),
    labelLarge = Lf.label,
    labelMedium = Lf.label.copy(fontSize = 12.sp),
    labelSmall = Lf.overline,
)

private val shapes = Shapes(
    extraSmall = RoundedCornerShape(10.dp),
    small = RoundedCornerShape(14.dp),
    medium = RoundedCornerShape(18.dp),
    large = RoundedCornerShape(24.dp),
    extraLarge = RoundedCornerShape(30.dp),
)

@Composable
fun LanefallTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = scheme, typography = typography, shapes = shapes) {
        // Light text by default, including over see-through containers.
        CompositionLocalProvider(LocalContentColor provides Palette.text, content = content)
    }
}
