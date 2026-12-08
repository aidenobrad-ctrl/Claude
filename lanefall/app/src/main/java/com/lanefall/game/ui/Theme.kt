package com.lanefall.game.ui

import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color

object Palette {
    val night = Color(0xFF0A0D26)
    val panel = Color(0xFF151A3C)
    val panelHigh = Color(0xFF1E2452)
    val cyan = Color(0xFF6CF3FF)
    val violet = Color(0xFF8C6CFF)
    val pink = Color(0xFFFF5FD2)
    val amber = Color(0xFFFFC15E)
    val red = Color(0xFFFF4060)
    val text = Color(0xFFE9ECFF)
    val dim = Color(0xFFB4BBE8)
    /** Glassy cards on the gradient backdrop. */
    val card = Color(0x24FFFFFF)
    val bar = Color(0xEB14163F)
    /** The menus' backdrop: indigo into violet into plum. */
    val backdrop = Brush.verticalGradient(listOf(Color(0xFF1B1E5C), Color(0xFF3A2A84), Color(0xFF6B3388)))
}

private val scheme = darkColorScheme(
    primary = Palette.cyan,
    onPrimary = Color(0xFF00202A),
    secondary = Palette.violet,
    onSecondary = Color.White,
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
    error = Palette.red,
)

@Composable
fun LanefallTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = scheme) {
        // Light text by default, including over see-through containers.
        CompositionLocalProvider(LocalContentColor provides Palette.text, content = content)
    }
}
