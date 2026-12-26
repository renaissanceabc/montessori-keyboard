package com.renaissance.montessorikeyboard

import android.content.res.AssetManager
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Shader
import android.graphics.Typeface
import com.renaissance.montessorikeyboard.core.BeadStair
import com.renaissance.montessorikeyboard.core.Box
import com.renaissance.montessorikeyboard.core.KeyLayer
import com.renaissance.montessorikeyboard.core.KeySlot
import com.renaissance.montessorikeyboard.core.KeyboardModel
import com.renaissance.montessorikeyboard.core.LetterKind
import com.renaissance.montessorikeyboard.core.Metrics
import com.renaissance.montessorikeyboard.core.Palette
import com.renaissance.montessorikeyboard.core.PlacedKey
import com.renaissance.montessorikeyboard.core.PopupLayout

/** Draws the keyboard's parts in dp: tray, tiles (face, edge, shadow), letters, beads, icons and the popup. */
internal class KeyboardPainter(assets: AssetManager, private val palette: Palette) {
    private val bold = Typeface.createFromAsset(assets, "AlloLearner-Bold.otf")
    private val medium = Typeface.createFromAsset(assets, "AlloLearner-Medium.otf")
    private val cursiveFace = Typeface.createFromAsset(assets, "PlaywriteUSTrad.ttf")

    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val text = Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG)
    private val icon =
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
            color = palette.keyInk
        }
    private val gradients = mutableMapOf<Pair<Float, Boolean>, Shader>()

    fun background(canvas: Canvas, panel: Box, tray: Box) {
        fill.color = palette.systemBand
        canvas.drawRect(panel.x.toFloat(), panel.y.toFloat(), panel.maxX.toFloat(), panel.maxY.toFloat(), fill)
        round(canvas, tray, TRAY_RADIUS, palette.tray)
        stroke.strokeWidth = 1f
        stroke.color = palette.trayEdge
        val lip = tray.grown(-0.5, -0.5)
        canvas.drawRoundRect(
            lip.x.toFloat(), lip.y.toFloat(), lip.maxX.toFloat(), lip.maxY.toFloat(), TRAY_RADIUS, TRAY_RADIUS, stroke)
    }

    fun rhyme(canvas: Canvas, word: String, slot: Box, divider: Boolean, pressed: Boolean, cursive: Boolean) {
        if (pressed) round(canvas, slot.grown(-4.0, -6.0), 7f, palette.chipTop)
        if (divider) {
            fill.color = palette.stripLine
            val x = slot.x.toFloat()
            canvas.drawRect(x - 0.5f, slot.midY.toFloat() - 12, x + 0.5f, slot.midY.toFloat() + 12, fill)
        }
        letters(canvas, word, slot, 21.0, cursive)
    }

    fun key(canvas: Canvas, key: PlacedKey, model: KeyboardModel, metrics: Metrics, down: Boolean, flash: Float) {
        val function = !key.slot.isTile
        val lit = key.slot == KeySlot.Shift && model.shifted || key.slot == KeySlot.Space && model.trackpad
        val sunk = down && !lit
        val face = if (sunk) key.box.copy(y = key.box.y + 2) else key.box

        // The soft shadow and the edge, then the face on top. A pressed face covers its edge.
        shadowed(if (sunk) 2f else 5f, if (sunk) 1f else 3f, palette.shadow) {
            round(canvas, face, RADIUS, palette.tileEdge)
        }
        round(canvas, key.box.copy(y = key.box.y + 2), RADIUS, if (function) palette.keyEdge else palette.tileEdge)
        if (lit) {
            round(canvas, face, RADIUS, palette.tilePressed)
        } else {
            gradient(canvas, face, RADIUS, function)
            if (!function) highlight(canvas, face)
            if (flash > 0) round(canvas, face, RADIUS, palette.tilePressed, flash)
        }
        content(canvas, key.slot, face, model, metrics, 1.0)
    }

    /** A larger copy of the tile under the finger, just above it, so small hands can see what they hit. */
    fun lifted(canvas: Canvas, key: PlacedKey, model: KeyboardModel, metrics: Metrics, alpha: Float, width: Double) {
        val tile = key.box
        val wide = tile.width * 1.45
        val x = (tile.midX - wide / 2).coerceIn(1.0, maxOf(width - wide - 1, 1.0))
        val box = Box(x, tile.y - tile.height * 1.1, wide, tile.height)
        val layer = canvas.saveLayerAlpha(null, (alpha * 255).toInt())
        shadowed(9f, 4f, palette.liftShadow) {
            round(canvas, box.copy(y = box.y + 2), 9f, palette.tileEdge)
        }
        gradient(canvas, box, 9f, function = false)
        content(canvas, key.slot, box, model, metrics, 1.42)
        canvas.restoreToCount(layer)
    }

    fun popup(canvas: Canvas, layout: PopupLayout, choices: List<String>, chosen: Int?, cursive: Boolean) {
        shadowed(12f, 6f, palette.popupShadow) { round(canvas, layout.frame, 12f, palette.popup) }
        choices.zip(layout.chips).forEachIndexed { index, (choice, chip) ->
            if (index == chosen) {
                round(canvas, chip, RADIUS, palette.tilePressed)
                stroke.strokeWidth = 3f
                stroke.color = palette.vowel
                val ring = chip.grown(-1.5, -1.5)
                canvas.drawRoundRect(
                    ring.x.toFloat(), ring.y.toFloat(), ring.maxX.toFloat(), ring.maxY.toFloat(), 5.5f, 5.5f, stroke)
            } else {
                round(canvas, chip.copy(y = chip.y + 2), RADIUS, palette.tileEdge)
                gradient(canvas, chip, RADIUS, function = false)
            }
            letters(canvas, choice, chip, 20.0, cursive)
        }
    }

    private fun content(canvas: Canvas, slot: KeySlot, box: Box, model: KeyboardModel, metrics: Metrics, zoom: Double) {
        when (slot) {
            is KeySlot.Letter ->
                letters(canvas, model.label(slot.letter), box, metrics.letterSize * zoom, model.settings.cursive)
            is KeySlot.Digit -> digit(canvas, slot.digit, box, metrics.markSize * zoom, model.settings.beads)
            is KeySlot.Mark -> plain(canvas, slot.mark, box, metrics.markSize * zoom, bold, palette.ink)
            KeySlot.Layer ->
                plain(canvas, if (model.layer == KeyLayer.LETTERS) "123" else "abc", box, 15.0, medium, palette.keyInk)
            KeySlot.Shift -> icon(canvas, if (model.capsLock) KeyIcons.capsLock else KeyIcons.shift, box)
            KeySlot.Delete -> icon(canvas, KeyIcons.delete, box)
            KeySlot.Globe -> icon(canvas, KeyIcons.globe, box)
            KeySlot.Return -> icon(canvas, KeyIcons.enter(model.field.returnLook), box)
            KeySlot.Space,
            KeySlot.Blank -> Unit
        }
    }

    /** A word in tile colors, blue vowels and red consonants, shrunk to fit if it must be. */
    private fun letters(canvas: Canvas, word: String, box: Box, size: Double, cursive: Boolean) {
        text.typeface = if (cursive) cursiveFace else bold
        text.textSize = (if (cursive) size * CURSIVE_SCALE else size).toFloat()
        val room = box.width.toFloat() - 4
        val wide = text.measureText(word)
        if (wide > room) text.textSize *= room / wide

        var x: Float
        val baseline: Float
        if (cursive) {
            // Lead-ins and loops push cursive to one side, so the ink is centered, not the advance. Down, every
            // letter shares a baseline with the short letters in the middle, as on a writing line.
            val ink = Rect().also { text.getTextBounds(word, 0, word.length, it) }
            val short = Rect().also { text.getTextBounds("x", 0, 1, it) }
            x = box.midX.toFloat() - ink.exactCenterX()
            baseline = box.midY.toFloat() + short.height() / 2f
        } else {
            x = box.midX.toFloat() - text.measureText(word) / 2
            baseline = baseline(box.midY.toFloat() - 1.5f)
        }
        word.forEachIndexed { index, letter ->
            text.color = palette.color(LetterKind.of(letter))
            // Drawn within the word, so cursive letters keep the shapes that join them.
            canvas.drawTextRun(word, index, index + 1, 0, word.length, x, baseline, false, text)
            x += text.getRunAdvance(word, index, index + 1, 0, word.length, false, index + 1)
        }
    }

    private fun plain(canvas: Canvas, label: String, box: Box, size: Double, face: Typeface, color: Int) {
        text.typeface = face
        text.textSize = size.toFloat()
        text.color = color
        canvas.drawText(
            label, box.midX.toFloat() - text.measureText(label) / 2, baseline(box.midY.toFloat() - 1.5f), text)
    }

    /** The numeral with its beads under it. Every numeral sits at the same height, 0 included. */
    private fun digit(canvas: Canvas, digit: Int, box: Box, size: Double, beads: Boolean) {
        if (!beads) return plain(canvas, digit.toString(), box, size, bold, palette.ink)
        val under = 3 + BeadStair.ROOM_UNDER_NUMERAL
        plain(canvas, digit.toString(), box.copy(height = box.height - under), size, bold, palette.ink)
        val line = text.fontMetrics.run { descent - ascent }
        val top = box.midY.toFloat() - 1.5f + (line - under.toFloat()) / 2 + 3
        val radius = (BeadStair.BEAD_SIZE / 2).toFloat()
        for ((x, y) in BeadStair.beads(digit)) {
            val cx = (box.midX + x).toFloat() + radius
            val cy = top + y.toFloat() + radius
            fill.color = OPAQUE or if (digit == 7) BeadStair.SEVEN_RIM else BeadStair.colors[digit]
            canvas.drawCircle(cx, cy, radius, fill)
            if (digit == 7) {
                fill.color = OPAQUE or BeadStair.colors[digit]
                canvas.drawCircle(cx, cy, radius - 1, fill)
            }
        }
    }

    /** The baseline that puts the font's line box around a middle. */
    private fun baseline(middle: Float) = text.fontMetrics.run { middle - (ascent + descent) / 2 }

    private fun icon(canvas: Canvas, glyph: KeyIcons.Glyph, box: Box) {
        canvas.save()
        canvas.translate(box.midX.toFloat() - glyph.width * glyph.scale / 2, box.midY.toFloat() - glyph.height * glyph.scale / 2)
        canvas.scale(glyph.scale, glyph.scale)
        icon.strokeWidth = 1.8f / glyph.scale
        canvas.drawPath(glyph.path, icon)
        canvas.restore()
    }

    private fun gradient(canvas: Canvas, box: Box, radius: Float, function: Boolean) {
        val height = box.height.toFloat()
        fill.color = OPAQUE
        fill.shader =
            gradients.getOrPut(height to function) {
                val top = if (function) palette.keyTop else palette.tileTop
                val bottom = if (function) palette.keyBottom else palette.tileBottom
                LinearGradient(0f, 0f, 0f, height, top, bottom, Shader.TileMode.CLAMP)
            }
        canvas.save()
        canvas.translate(box.x.toFloat(), box.y.toFloat())
        canvas.drawRoundRect(0f, 0f, box.width.toFloat(), height, radius, radius, fill)
        canvas.restore()
        fill.shader = null
    }

    /** The light along the top of a letter tile. */
    private fun highlight(canvas: Canvas, box: Box) {
        stroke.strokeWidth = 1f
        stroke.color = palette.tileHighlight
        canvas.save()
        canvas.clipRect(box.x.toFloat(), box.y.toFloat(), box.maxX.toFloat(), box.y.toFloat() + 1)
        canvas.drawRoundRect(
            box.x.toFloat() + 0.5f, box.y.toFloat() + 0.5f, box.maxX.toFloat() - 0.5f, box.maxY.toFloat() - 0.5f,
            RADIUS, RADIUS, stroke)
        canvas.restore()
    }

    private fun round(canvas: Canvas, box: Box, radius: Float, color: Int, alpha: Float = 1f) {
        fill.color = color
        if (alpha < 1) fill.alpha = (fill.alpha * alpha).toInt()
        canvas.drawRoundRect(
            box.x.toFloat(), box.y.toFloat(), box.maxX.toFloat(), box.maxY.toFloat(), radius, radius, fill)
    }

    private inline fun shadowed(blur: Float, dy: Float, color: Int, draw: () -> Unit) {
        fill.setShadowLayer(blur, 0f, dy, color)
        draw()
        fill.clearShadowLayer()
    }

    private companion object {
        const val RADIUS = 7f
        const val TRAY_RADIUS = Metrics.TRAY_RADIUS.toFloat()

        /** Cursive is drawn smaller than print so its loops fit the same tile. */
        const val CURSIVE_SCALE = 0.78
        const val OPAQUE = 0xFF000000.toInt()
    }
}
