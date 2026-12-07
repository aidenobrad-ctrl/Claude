package com.lanefall.game.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.dp

/** Lanefall's own line icons (24x24). */
object LfIcons {
    private fun stroke(name: String, vararg paths: String, filled: List<String> = emptyList()): ImageVector {
        val b = ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f)
        for (p in paths) {
            b.addPath(
                pathData = PathParser().parsePathString(p).toNodes(),
                stroke = SolidColor(Color.Black),
                strokeLineWidth = 2f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round,
            )
        }
        for (p in filled) {
            b.addPath(pathData = PathParser().parsePathString(p).toNodes(), fill = SolidColor(Color.Black))
        }
        return b.build()
    }

    val Note = stroke("note", "M9 18V5l11-2v13", filled = listOf(
        "M9 18a3 3 0 1 1 -6 0a3 3 0 1 1 6 0z", "M20 16a3 3 0 1 1 -6 0a3 3 0 1 1 6 0z",
    ))
    val Shuffle = stroke(
        "shuffle", "M3 7h3.5c2 0 3.2 1 4.3 2.6l2.4 4.8c1.1 1.6 2.3 2.6 4.3 2.6H21",
        "M3 17h3.5c1.4 0 2.4-.5 3.2-1.3", "M14.3 8.3C15.1 7.5 16.1 7 17.5 7H21", "M18 4l3 3-3 3", "M18 14l3 3-3 3",
    )
    val Lists = stroke("lists", "M4 6h12", "M4 11h12", "M4 16h7", filled = listOf("M15 13.5v6.5l5.5-3.25z"))
    val Link = stroke(
        "link", "M10 14a4.2 4.2 0 0 0 6 0l3-3a4.2 4.2 0 0 0-6-6l-1 1",
        "M14 10a4.2 4.2 0 0 0-6 0l-3 3a4.2 4.2 0 0 0 6 6l1-1",
    )
    val Gauge = stroke("gauge", "M4 17a8 8 0 1 1 16 0", "M12 17l4-5")
    val Import = stroke("import", "M12 4v11", "M7.5 10.5L12 15l4.5-4.5", "M5 20h14")
}
