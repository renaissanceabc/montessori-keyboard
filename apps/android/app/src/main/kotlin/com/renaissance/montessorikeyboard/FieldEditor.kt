package com.renaissance.montessorikeyboard

import android.view.KeyEvent
import android.view.inputmethod.InputConnection
import java.text.BreakIterator
import kotlin.math.abs

/** Edits the text in the open field, through the connection Android gives the keyboard. */
internal class FieldEditor(private val connection: () -> InputConnection?) {
    /** The cursor, or -1 when the field hasn't said. */
    var cursor = -1

    fun insert(text: String) {
        connection()?.commitText(text, 1)
    }

    /** Takes off a selection, or one whole character as a person sees it: a flag or a family is several code points. */
    fun deleteBackward() {
        val input = connection() ?: return
        val before = input.getTextBeforeCursor(CONTEXT, 0)
        if (!input.getSelectedText(0).isNullOrEmpty()) {
            input.commitText("", 1)
        } else if (before.isNullOrEmpty()) {
            // The field can't say what's there (a terminal, a game), or it has its own idea of delete.
            input.sendKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_DEL))
            input.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_DEL))
        } else {
            input.deleteSurroundingText(lastCharacterLength(before.toString()), 0)
        }
    }

    fun replaceBefore(count: Int, text: String) {
        val input = connection() ?: return
        input.beginBatchEdit()
        input.deleteSurroundingText(count, 0)
        input.commitText(text, 1)
        input.endBatchEdit()
    }

    fun textBeforeCursor(): String = connection()?.getTextBeforeCursor(CONTEXT, 0)?.toString().orEmpty()

    /** Moves by whole code points and stops at the ends. Arrow keys would leave the field there. */
    fun moveCursor(offset: Int) {
        val input = connection() ?: return
        if (cursor < 0) return
        val room = 2 * abs(offset)
        val text = (if (offset < 0) input.getTextBeforeCursor(room, 0) else input.getTextAfterCursor(room, 0)) ?: return
        val steps = minOf(abs(offset), Character.codePointCount(text, 0, text.length))
        cursor +=
            if (offset < 0) Character.offsetByCodePoints(text, text.length, -steps) - text.length
            else Character.offsetByCodePoints(text, 0, steps)
        input.setSelection(cursor, cursor)
    }

    private fun lastCharacterLength(text: String): Int {
        val characters = BreakIterator.getCharacterInstance().apply { setText(text) }
        return characters.last() - characters.previous()
    }

    private companion object {
        /** Enough text before the cursor for the longest word and the space after it. */
        const val CONTEXT = 64
    }
}
