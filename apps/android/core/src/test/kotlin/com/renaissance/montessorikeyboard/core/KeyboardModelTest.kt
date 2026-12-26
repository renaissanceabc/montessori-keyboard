package com.renaissance.montessorikeyboard.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class KeyboardModelTest {
    private class Page(var text: String = "") : KeyboardHost {
        var entered = 0

        override fun insert(text: String) {
            this.text += text
        }

        override fun deleteBackward() {
            text = text.dropLast(1)
        }

        override fun replaceBefore(count: Int, text: String) {
            this.text = this.text.dropLast(count) + text
        }

        override fun textBeforeCursor() = text

        override fun enter() {
            entered++
        }

        override fun moveCursor(offset: Int) = Unit

        override fun click() = Unit
    }

    private val page = Page()
    private val model = KeyboardModel(KeyboardSettings(), page)

    private fun type(text: String) = text.forEach { if (it == ' ') model.tapSpace() else model.tap(it) }

    @Test
    fun `typing a word offers three rhymes, and one swaps in`() {
        type("cat ")
        assertEquals(listOf("bat", "hat", "mat"), model.rhymes)
        model.swap("hat")
        assertEquals("hat ", page.text)
        assertEquals(listOf("bat", "cat", "mat"), model.rhymes)
    }

    @Test
    fun `a swap keeps the capital`() {
        page.text = "My Dog"
        model.refresh()
        model.swap(model.rhymes.first())
        assertEquals("My Fog", page.text)
    }

    @Test
    fun `words that only look alike get no rhymes`() {
        for (word in listOf("what", "great", "put", "a", "")) assertEquals(emptyList(), WordFamilies.rhymes(word, 3), word)
        assertEquals(listOf("grow", "show", "low"), WordFamilies.rhymes("snow", 3))
        assertEquals(listOf("how", "now", "wow"), WordFamilies.rhymes("Cow", 3))
    }

    @Test
    fun `a password never reaches the strip`() {
        page.text = "cat"
        model.fit(FieldTraits(secret = true))
        assertEquals(emptyList(), model.rhymes)
        type("hat")
        assertEquals(emptyList(), model.rhymes)
        assertFalse(model.field.smartQuotes)
    }

    @Test
    fun `holding a letter opens its teams, and lifting types the choice`() {
        assertTrue(model.hold('s'))
        assertEquals(listOf("s", "sh"), model.popupChoices)
        model.choose(1)
        model.liftFromPopup()
        assertEquals("sh", page.text)
        assertEquals(null, model.popupLetter)
    }

    @Test
    fun `lifting away from every team leaves the popup to be tapped`() {
        model.hold('t')
        model.choose(null)
        model.liftFromPopup()
        assertEquals("", page.text)
        model.pick(2)
        assertEquals("tch", page.text)
    }

    @Test
    fun `a letter with no teams doesn't hold`() {
        assertFalse(model.hold('b'))
        model.settings = KeyboardSettings(phonograms = false)
        assertFalse(model.hold('s'))
    }

    @Test
    fun `shift is for one letter, twice quickly locks it`() {
        model.settings = KeyboardSettings(capitalsWithShift = true)
        model.tapShift(1_000)
        type("ab")
        model.tapShift(2_000)
        model.tapShift(2_200)
        type("cd")
        model.toggleLayer()
        model.toggleLayer()
        type("e")
        model.tapShift(3_000)
        type("f")
        model.tapShift(4_000)
        model.tapShift(4_400)
        type("g")
        assertEquals("AbCDEfg", page.text)
    }

    @Test
    fun `without capitals shift does nothing`() {
        model.tapShift(0)
        type("a")
        assertEquals("a", page.text)
    }

    @Test
    fun `a capital letter offers capital teams`() {
        model.settings = KeyboardSettings(capitalsWithShift = true)
        model.tapShift(0)
        model.hold('s')
        model.pick(1)
        type("e")
        assertEquals("She", page.text)
    }

    @Test
    fun `quotes curl in text and stay straight in an address`() {
        type("don")
        model.tap("'")
        type("t ")
        model.tap("\"")
        assertEquals("don’t “", page.text)
        page.text = ""
        model.fit(FieldTraits(kind = FieldKind.WEB))
        model.tap("'")
        assertEquals("'", page.text)
    }

    @Test
    fun `a number field opens on 123, and an app restarting the field keeps the layer`() {
        model.fit(FieldTraits(kind = FieldKind.NUMBER))
        assertEquals(KeyLayer.NUMBERS, model.layer)
        model.fit(FieldTraits())
        assertEquals(KeyLayer.LETTERS, model.layer)
        model.toggleLayer()
        model.fit(FieldTraits(), restarting = true)
        assertEquals(KeyLayer.NUMBERS, model.layer)
    }

    @Test
    fun `a press types once, lifts after a hold, and never types when cancelled or repeating`() {
        assertEquals(KeyPress.Release.TAP, KeyPress(repeats = false).end())
        assertEquals(KeyPress.Release.LIFT, KeyPress(repeats = false).apply { hold() }.end())
        assertEquals(KeyPress.Release.NONE, KeyPress(repeats = true).end())
        assertEquals(KeyPress.Release.NONE, KeyPress(repeats = false).apply { cancel() }.end())
        val press = KeyPress(repeats = false)
        press.end()
        assertEquals(KeyPress.Release.NONE, press.end())
    }
}
