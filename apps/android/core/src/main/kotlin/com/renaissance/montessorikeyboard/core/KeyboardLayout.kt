package com.renaissance.montessorikeyboard.core

import kotlin.math.abs

/** A rectangle in dp, from the keyboard view's top left corner. */
data class Box(val x: Double, val y: Double, val width: Double, val height: Double) {
    val maxX: Double
        get() = x + width

    val maxY: Double
        get() = y + height

    val midX: Double
        get() = x + width / 2

    val midY: Double
        get() = y + height / 2

    fun contains(px: Double, py: Double): Boolean = px >= x && px < maxX && py >= y && py < maxY

    fun grown(dx: Double, dy: Double): Box = Box(x - dx, y - dy, width + 2 * dx, height + 2 * dy)
}

/** The keyboard's sizes in dp: iOS's numbers, so a tile is the same size on both. */
data class Metrics(val tablet: Boolean = false, val compact: Boolean = false, val strip: Boolean = true) {
    val tile: Double = (if (tablet) 60.0 else 43.0) - if (compact) 10 else 0
    val rowGap: Double = (if (tablet) 11.0 else 9.0) - if (compact) 4 else 0
    val topInset: Double = if (tablet) 8.0 else 5.0
    val bottomInset: Double = if (tablet) 4.0 else 2.0
    val stripHeight: Double = if (!strip) 0.0 else if (tablet) 44.0 else 42.0

    private val scale = if (tablet) 60.0 / 46 else 1.0
    val letterSize: Double = 26 * scale - if (compact) 4 else 0
    val markSize: Double = 22 * scale - if (compact) 3 else 0

    /** How tall the keyboard looks: what the app above makes room for. */
    val height: Double = stripHeight + topInset + 4 * tile + 3 * rowGap + bottomInset + TRAY_MARGIN

    /**
     * Clear room above the keyboard that it can still draw in, so the popup over the top row never covers the key
     * under the finger. iOS clips a keyboard to its frame, so the popup there slides down over the key instead.
     */
    val headroom: Double =
        maxOf(maxOf(PopupLayout.HEIGHT + PopupLayout.LIFT, tile * 1.1) + SHADOW_ROOM - stripHeight - topInset, 0.0)

    val viewHeight: Double
        get() = headroom + height

    companion object {
        const val TRAY_MARGIN = 4.0
        const val TRAY_PADDING = 3.0
        const val TRAY_RADIUS = 14.0
        private const val SHADOW_ROOM = 6.0
    }
}

data class PlacedKey(val slot: KeySlot, val box: Box)

/** Every key, the tray and the strip's slots, placed for a width. */
class KeyboardLayout(rows: List<List<RowKey>>, val width: Double, val metrics: Metrics) {
    val tray: Box =
        Box(
            Metrics.TRAY_MARGIN,
            metrics.headroom + metrics.stripHeight,
            width - 2 * Metrics.TRAY_MARGIN,
            metrics.height - metrics.stripHeight - Metrics.TRAY_MARGIN,
        )

    val keys: List<PlacedKey> =
        rows.flatMapIndexed { index, row ->
            val left = tray.x + Metrics.TRAY_PADDING
            val y = tray.y + metrics.topInset + index * (metrics.tile + metrics.rowGap)
            RowLayout.place(row, tray.width - 2 * Metrics.TRAY_PADDING).mapNotNull { (slot, span) ->
                if (slot == KeySlot.Blank) null else PlacedKey(slot, Box(left + span.x, y, span.width, metrics.tile))
            }
        }

    val stripSlots: List<Box> =
        if (metrics.stripHeight == 0.0) emptyList()
        else {
            val each = (width - 2 * STRIP_INSET) / KeyboardModel.RHYME_SLOTS
            List(KeyboardModel.RHYME_SLOTS) {
                Box(STRIP_INSET + it * each, metrics.headroom, each, metrics.stripHeight)
            }
        }

    /** The key at a point. Each key takes half the gap around it, so a tap between two tiles still types. */
    fun keyAt(x: Double, y: Double): PlacedKey? =
        keys.firstOrNull { it.box.grown(RowLayout.SPACING / 2 + SEAM, metrics.rowGap / 2 + SEAM).contains(x, y) }

    private companion object {
        const val STRIP_INSET = 8.0

        /** Neighbors overlap by a hair, so rounding never leaves a dead line between them. */
        const val SEAM = 0.01
    }
}

/**
 * Where the phonogram popup and its choices sit. The letter's own chip sits over the held key and its teams run on to
 * the right; near an edge, the letter takes the slot nearest the key and the teams fill the rest in order, so a wobble
 * of the finger keeps the letter.
 */
class PopupLayout(val anchor: Box, count: Int, width: Double) {
    val frame: Box
    val chips: List<Box>

    init {
        val room = (width - 2 * MARGIN - 2 * INSET - (count - 1) * GAP) / count
        val chip = minOf(CHIP_WIDTH, room)
        val total = count * chip + (count - 1) * GAP + 2 * INSET
        val x = minOf(maxOf(anchor.midX - INSET - chip / 2, MARGIN), width - MARGIN - total)
        val y = maxOf(anchor.y - LIFT - HEIGHT, 0.0)
        frame = Box(x, y, total, HEIGHT)
        val slots = List(count) { Box(x + INSET + it * (chip + GAP), y + INSET, chip, CHIP_HEIGHT) }
        val home = slots.indices.minBy { abs(slots[it].midX - anchor.midX) }
        chips = slots.indices.map { if (it == 0) slots[home] else slots[if (it <= home) it - 1 else it] }
    }

    /** The choice nearest the finger, while it stays near the popup and the held key. */
    fun choice(x: Double, y: Double): Int? {
        if (y < frame.y - 40 || y > anchor.maxY + 24 || x < frame.x - 24 || x > frame.maxX + 24) return null
        return chips.indices.minBy { abs(chips[it].midX - x) }
    }

    companion object {
        const val CHIP_WIDTH = 38.0
        const val CHIP_HEIGHT = 44.0
        const val GAP = 5.0
        const val INSET = 6.0
        const val MARGIN = 4.0
        const val LIFT = 4.0
        const val HEIGHT = CHIP_HEIGHT + 2 * INSET + 2
    }
}
