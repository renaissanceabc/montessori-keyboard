package com.renaissance.montessorikeyboard.core

import kotlin.math.abs
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/** The layout's rules, checked over every kind of keyboard at many widths, as `KeyRowsTests` does on iOS. */
class LayoutTest {
    private data class Case(val order: KeyOrder, val capitals: Boolean, val globe: Boolean, val field: FieldKind, val metrics: Metrics, val width: Double) {
        val letters = KeyboardLayout(KeyboardRows.letters(order, capitals) + listOf(KeyboardRows.bottom(globe, field)), width, metrics)
        val numbers = KeyboardLayout(KeyboardRows.numbers(order) + listOf(KeyboardRows.bottom(globe, field)), width, metrics)
    }

    private fun everyCase(check: (Case) -> Unit) {
        val random = Random(7)
        val flags = listOf(false, true)
        for (order in KeyOrder.entries) for (capitals in flags) for (globe in flags) for (field in FieldKind.entries)
            for (tablet in flags) for (compact in flags) for (strip in flags) repeat(10) {
                check(Case(order, capitals, globe, field, Metrics(tablet, compact, strip), random.nextDouble(320.0, 1400.0)))
            }
    }

    private fun near(a: Double, b: Double) = abs(a - b) < 0.01

    private fun KeyboardLayout.box(slot: KeySlot) = keys.single { it.slot == slot }.box

    @Test
    fun `each order has every letter once, in rows of at most ten`() {
        for (order in KeyOrder.entries) {
            assertEquals(('a'..'z').toList(), order.rows.joinToString("").toList().sorted())
            assertTrue(order.rows.all { it.length <= 10 })
        }
    }

    @Test
    fun `every tile is the same width and stays inside the margins`() = everyCase { case ->
        // The five marks beside delete on 123 share seven letters' room, so they are wider on purpose.
        val wideRow = case.numbers.box(KeySlot.Delete).y
        val tiles = case.letters.keys.filter { it.slot.isTile } + case.numbers.keys.filter { it.slot.isTile && it.box.y != wideRow }
        assertTrue(tiles.all { near(it.box.width, tiles.first().box.width) }, "$case")
        for (layout in listOf(case.letters, case.numbers)) {
            assertTrue(layout.keys.all { it.box.x >= Metrics.EDGE_MARGIN - 0.1 && it.box.maxX <= layout.width - Metrics.EDGE_MARGIN + 0.1 }, "$case")
            assertTrue(layout.keys.all { it.box.maxY <= layout.metrics.viewHeight - Metrics.BOTTOM_MARGIN }, "$case")
        }
    }

    @Test
    fun `delete and the bottom row stay put when the layer changes`() = everyCase { case ->
        for (slot in listOf(KeySlot.Delete, KeySlot.Space, KeySlot.Return, KeySlot.Layer)) {
            val (a, b) = case.letters.box(slot) to case.numbers.box(slot)
            assertTrue(near(a.x, b.x) && near(a.width, b.width) && near(a.y, b.y), "$case $slot")
        }
        assertTrue(near(case.letters.box(KeySlot.Delete).maxX, case.letters.box(KeySlot.Return).maxX), "$case")
    }

    @Test
    fun `turning capitals on moves no key`() {
        for (order in KeyOrder.entries) {
            val (off, on) = listOf(false, true).map { KeyboardLayout(KeyboardRows.letters(order, it), 360.0, Metrics()) }
            assertEquals(off.keys, on.keys.filter { it.slot != KeySlot.Shift })
        }
    }

    @Test
    fun `a tap in the gap between two tiles still finds one`() = everyCase { case ->
        val row = case.letters.keys.filter { it.slot is KeySlot.Letter }.groupBy { it.box.y }.values
        for ((left, right) in row.flatMap { it.zipWithNext() }) {
            val found = case.letters.keyAt((left.box.maxX + right.box.x) / 2, left.box.midY)
            assertTrue(found == left || found == right, "$case")
        }
    }

    @Test
    fun `on a phone the keyboard is as tall as on iPhone`() {
        assertEquals(252.0, Metrics().height)
        assertEquals(210.0, Metrics(strip = false).height)
    }

    @Test
    fun `the popup fits, starts on the letter and never covers the held key`() = everyCase { case ->
        for (key in case.letters.keys) {
            val letter = (key.slot as? KeySlot.Letter)?.letter ?: continue
            val popup = PopupLayout(key.box, Phonograms.teams(letter).size + 1, case.width, case.letters.metrics.scale)
            assertTrue(popup.frame.x >= 0 && popup.frame.maxX <= case.width && popup.frame.y >= 0, "$case $letter")
            assertTrue(popup.frame.maxY <= key.box.y, "$case $letter")
            assertEquals(0, popup.choice(key.box.midX, key.box.midY), "$case $letter")
        }
    }

    @Test
    fun `sliding far from the popup chooses nothing`() {
        val layout = KeyboardLayout(KeyboardRows.letters(KeyOrder.ABC, false), 360.0, Metrics())
        val key = assertNotNull(layout.keys.find { it.slot == KeySlot.Letter('s') })
        val popup = PopupLayout(key.box, 2, 360.0)
        assertEquals(null, popup.choice(key.box.midX, key.box.maxY + 60))
        assertEquals(1, popup.choice(popup.chips[1].midX, popup.chips[1].midY))
    }
}
