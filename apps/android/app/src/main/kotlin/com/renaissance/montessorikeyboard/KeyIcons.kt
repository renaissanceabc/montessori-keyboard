package com.renaissance.montessorikeyboard

import android.graphics.Path
import com.renaissance.montessorikeyboard.core.ReturnLook

/** The function keys' icons: the iOS app's strokes, point for point. Only the globe is new, since iOS supplies one. */
internal object KeyIcons {
    class Glyph(val width: Float, val height: Float, val scale: Float, build: Path.() -> Unit) {
        val path = Path().apply(build)
    }

    private fun Path.line(vararg points: Float) {
        moveTo(points[0], points[1])
        for (i in 2 until points.size step 2) lineTo(points[i], points[i + 1])
    }

    val shift =
        Glyph(24f, 24f, 22 / 24f) {
            line(12f, 4f, 4f, 12f, 8.5f, 12f, 8.5f, 19f, 15.5f, 19f, 15.5f, 12f, 20f, 12f)
            close()
        }

    /** Shift with a bar under it. */
    val capsLock =
        Glyph(24f, 24f, 22 / 24f) {
            line(12f, 3f, 4f, 11f, 8.5f, 11f, 8.5f, 17f, 15.5f, 17f, 15.5f, 11f, 20f, 11f)
            close()
            line(8.5f, 21f, 15.5f, 21f)
        }

    val delete =
        Glyph(26f, 22f, 25 / 26f) {
            line(8f, 3f, 23f, 3f, 23f, 19f, 8f, 19f, 2f, 11f)
            close()
            line(12f, 8f, 18f, 14f)
            line(18f, 8f, 12f, 14f)
        }

    val globe =
        Glyph(24f, 24f, 21 / 24f) {
            addCircle(12f, 12f, 9f, Path.Direction.CW)
            addOval(8f, 3f, 16f, 21f, Path.Direction.CW)
            line(3f, 12f, 21f, 12f)
        }

    private val newline =
        Glyph(24f, 22f, 22 / 24f) {
            line(20f, 4f, 20f, 11f)
            arcTo(14f, 8f, 20f, 14f, 0f, 90f, false)
            lineTo(5f, 14f)
            line(9f, 10f, 5f, 14f, 9f, 18f)
        }

    private val search =
        Glyph(24f, 24f, 21 / 24f) {
            addCircle(10f, 10f, 6.5f, Path.Direction.CW)
            line(15f, 15f, 20.5f, 20.5f)
        }

    private val send =
        Glyph(24f, 24f, 21 / 24f) {
            line(12f, 20f, 12f, 4f)
            line(6f, 10f, 12f, 4f, 18f, 10f)
        }

    private val go =
        Glyph(24f, 24f, 21 / 24f) {
            line(4f, 12f, 20f, 12f)
            line(14f, 6f, 20f, 12f, 14f, 18f)
        }

    private val done = Glyph(24f, 24f, 21 / 24f) { line(4f, 12.5f, 9f, 17.5f, 20f, 6.5f) }

    fun enter(look: ReturnLook): Glyph =
        when (look) {
            ReturnLook.NEWLINE -> newline
            ReturnLook.SEARCH -> search
            ReturnLook.SEND -> send
            ReturnLook.GO -> go
            ReturnLook.DONE -> done
        }
}
