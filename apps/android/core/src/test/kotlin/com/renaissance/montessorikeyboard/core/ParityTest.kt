package com.renaissance.montessorikeyboard.core

import java.io.File
import kotlin.math.roundToInt
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** The tables and colors copied from the iOS app, checked against its Swift. */
class ParityTest {
    private fun swift(path: String) = File("../../ios/Sources/$path").readText()

    private fun strings(text: String) = Regex("\"([a-z]+)\"").findAll(text).map { it.groupValues[1] }.toList()

    private fun table(source: String, name: String): Map<String, List<String>> {
        val body = source.substringAfter("static let $name:").substringBefore("\n    ]")
        return Regex("\"(\\w+)\": \\[(.*?)]").findAll(body).associate { it.groupValues[1] to strings(it.groupValues[2]) }
    }

    @Test
    fun `word families are the iOS app's`() {
        val source = swift("Core/WordFamilies.swift")
        assertEquals(table(source, "families"), WordFamilies.families)
        assertEquals(table(source, "listed"), WordFamilies.listed)
        assertEquals(strings(source.lines().single { "let unlike" in it }).toSet(), WordFamilies.unlike)
        assertTrue(WordFamilies.families.size > 50)
    }

    @Test
    fun `phonograms are the iOS app's`() {
        val swift = table(swift("Core/Phonograms.swift"), "byLetter").mapKeys { it.key.single() }
        assertEquals(swift, Phonograms.byLetter)
        assertTrue(swift.isNotEmpty())
    }

    @Test
    fun `key orders are the iOS app's`() {
        val source = swift("Core/Letters.swift")
        for (order in KeyOrder.entries) {
            val line = source.lines().single { "case .${order.name.lowercase()}:" in it }
            assertEquals(strings(line), order.rows)
        }
    }

    @Test
    fun `bead colors are the iOS app's`() {
        val body = swift("Core/Beads.swift").substringAfter("let colors").substringBefore("\n    ]")
        val colors = Regex("0x([0-9A-F]{6})").findAll(body).map { it.groupValues[1].toInt(16) }.toList()
        assertEquals(colors, BeadStair.colors.toList())
    }

    @Test
    fun `every palette color is the iOS app's`() {
        val source = swift("UI/Theme.swift")
        val colors = Palette::class.java.declaredFields.filter { it.type == Int::class.java }
        assertTrue(colors.size > 15)
        for ((name, palette) in mapOf("maple" to Palette.maple, "walnut" to Palette.walnut)) {
            val body = source.substringAfter("let $name = Palette(").substringBefore("\n    )")
            for (color in colors) {
                color.isAccessible = true
                val value = Regex("\\b${color.name}: (.*?),?\\n").find(body)!!.groupValues[1]
                assertEquals(argb(value), color.getInt(palette), "$name ${color.name}")
            }
        }
    }

    private fun argb(swift: String): Int {
        val rgb =
            when {
                swift.startsWith(".white") -> 0xFFFFFF
                swift.startsWith(".black") -> 0
                else -> Regex("0x([0-9A-F]{6})").find(swift)!!.groupValues[1].toInt(16)
            }
        val opacity = Regex("opacity[:(] ?([0-9.]+)").find(swift)?.groupValues?.get(1)?.toDouble() ?: 1.0
        return ((opacity * 255).roundToInt() shl 24) or rgb
    }
}
