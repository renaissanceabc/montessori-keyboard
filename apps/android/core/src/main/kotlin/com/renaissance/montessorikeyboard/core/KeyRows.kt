package com.renaissance.montessorikeyboard.core

/** What sits in one place on a row of keys. */
sealed interface KeySlot {
    data class Letter(val letter: Char) : KeySlot

    data class Digit(val digit: Int) : KeySlot

    data class Mark(val mark: String) : KeySlot

    data object Shift : KeySlot

    /** An empty space: where shift sits when capitals are off, and under it on the 123 layer. */
    data object Blank : KeySlot

    data object Delete : KeySlot

    /** 123 on the letters, abc on the numbers. */
    data object Layer : KeySlot

    data object Globe : KeySlot

    data object Space : KeySlot

    data object Return : KeySlot

    /** A letter, digit or mark: a tile one unit wide, rather than a function key or an empty space. */
    val isTile: Boolean
        get() = this is Letter || this is Digit || this is Mark
}

/**
 * One place on a row: its share of the ten-tile grid, and whether it also shares whatever room the row has left.
 * [slots] is one key, or a run of marks that together take the room of [weight] tiles, gaps included.
 */
data class RowKey(val slots: List<KeySlot>, val weight: Double = 1.0, val fills: Boolean = false) {
    constructor(slot: KeySlot, weight: Double = 1.0, fills: Boolean = false) : this(listOf(slot), weight, fills)

    val spans: Boolean
        get() = slots.size > 1
}

/** The keyboard's rows, top to bottom, for each layer. */
object KeyboardRows {
    private fun functionWeight(order: KeyOrder) = if (order == KeyOrder.ABC) 1.0 else 1.45

    private fun marks(text: String) = text.map { KeySlot.Mark(it.toString()) }

    /** The last row starts with shift (or an empty space) and ends with delete, so neither moves when capitals change. */
    fun letters(order: KeyOrder, capitals: Boolean): List<List<RowKey>> {
        val side = functionWeight(order)
        val rows = order.rows.map { row -> row.map { RowKey(KeySlot.Letter(it)) } }
        val shift = RowKey(if (capitals) KeySlot.Shift else KeySlot.Blank, side, fills = true)
        return rows.dropLast(1) + listOf(listOf(shift) + rows.last() + RowKey(KeySlot.Delete, side, fills = true))
    }

    /** Digits, then marks. Delete sits exactly where it is on the letters. */
    fun numbers(order: KeyOrder): List<List<RowKey>> {
        val side = functionWeight(order)
        return listOf(
            (1..9).plus(0).map { RowKey(KeySlot.Digit(it)) },
            marks("-/:;()$&@").map { RowKey(it) },
            listOf(
                RowKey(KeySlot.Blank, side, fills = true),
                RowKey(marks(".,?!'"), order.rows.last().length.toDouble()),
                RowKey(KeySlot.Delete, side, fills = true),
            ),
        )
    }

    /** 123, the globe when there is another keyboard to go to, space, the field's marks and return. */
    fun bottom(globe: Boolean, field: FieldKind = FieldKind.TEXT): List<RowKey> {
        val marks = field.bottomMarks
        val layer = if (globe) 1.5 else if (marks.isEmpty()) 2.3 else 1.6
        val back = if (marks.isNotEmpty()) 1.6 else if (globe) 2.0 else 2.3
        val others = layer + (if (globe) 1.2 else 0.0) + marks.size + back
        // Just under the grid's ten tiles, so rounding never tips the row over it.
        val space = if (marks.isNotEmpty()) 9.9 - others else if (globe) 4.6 else 5.0
        return buildList {
            add(RowKey(KeySlot.Layer, layer, fills = true))
            if (globe) add(RowKey(KeySlot.Globe, 1.2, fills = true))
            add(RowKey(KeySlot.Space, space, fills = true))
            marks.forEach { add(RowKey(KeySlot.Mark(it))) }
            add(RowKey(KeySlot.Return, back, fills = true))
        }
    }
}

/** Where each key on a row goes: a ten-tile grid, so a tile is the same width in every row. */
object RowLayout {
    const val SPACING = 6.0
    private const val COLUMNS = 10

    data class Span(val x: Double, val width: Double) {
        val maxX: Double
            get() = x + width
    }

    /** A span for every place on the row. A row with no filling key sits in the middle. */
    fun spans(keys: List<RowKey>, width: Double): List<Span> {
        if (keys.isEmpty()) return emptyList()
        val inner = keys.map { if (it.spans) maxOf(it.weight - 1, 0.0) * SPACING else 0.0 }
        val gaps = SPACING * (keys.size - 1) + inner.sum()
        val weight = keys.sumOf { it.weight }
        var unit = (width - SPACING * (COLUMNS - 1)) / COLUMNS
        if (weight * unit + gaps > width) unit = (width - gaps) / weight
        val fillWeight = keys.filter { it.fills }.sumOf { it.weight }
        val spare = if (fillWeight > 0) maxOf(width - (weight * unit + gaps), 0.0) else 0.0
        val widths =
            keys.indices.map { i ->
                keys[i].weight * unit + inner[i] + if (keys[i].fills) spare * keys[i].weight / fillWeight else 0.0
            }
        var x = (width - widths.sum() - SPACING * (keys.size - 1)) / 2
        return widths.map { keyWidth -> Span(x, keyWidth).also { x += keyWidth + SPACING } }
    }

    /** Each key with its span, a run of marks cut into its own keys. */
    fun place(keys: List<RowKey>, width: Double): List<Pair<KeySlot, Span>> =
        keys.zip(spans(keys, width)).flatMap { (key, span) ->
            val each = (span.width - SPACING * (key.slots.size - 1)) / key.slots.size
            key.slots.mapIndexed { i, slot -> slot to Span(span.x + i * (each + SPACING), each) }
        }
}
