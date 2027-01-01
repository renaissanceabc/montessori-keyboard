package com.renaissance.montessorikeyboard.core

/** What the keyboard does to the text it types into. The input method wires it to its `InputConnection`. */
interface KeyboardHost {
    fun insert(text: String)

    fun deleteBackward()

    /** Takes [count] characters off before the cursor and types [text] there, as one edit. */
    fun replaceBefore(count: Int, text: String)

    /** The text just before the cursor. A few words are enough. */
    fun textBeforeCursor(): String

    /** Return: the field's own action (search, send), or a new line. */
    fun enter()

    fun moveCursor(offset: Int)

    fun click()
}

enum class KeyLayer {
    LETTERS,
    NUMBERS,
}

/** The keyboard's state: which layer, shift, the phonogram popup and the strip. The view reads it; taps go through it. */
class KeyboardModel(settings: KeyboardSettings, private val host: KeyboardHost) {
    /** Called after anything a view shows may have changed. */
    var onChange: () -> Unit = {}

    var settings: KeyboardSettings = settings
        set(value) {
            val old = field
            field = value
            // Drop any state the new settings no longer allow.
            if (!value.capitalsWithShift) letGoOfShift()
            if (!value.phonograms || value.order != old.order) closePopup()
            onChange()
        }

    var layer = KeyLayer.LETTERS
        private set

    var shifted = false
        private set

    /** Shift tapped twice quickly: capitals until shift is tapped again. */
    var capsLock = false
        private set

    private var shiftedAt: Long? = null

    var field = FieldTraits()
        private set

    /** Space is held down and the finger moves the cursor. */
    var trackpad = false
        private set

    /** The letter whose phonograms are showing, if the popup is open. */
    var popupLetter: Char? = null
        private set

    /** The popup choice under the finger: 0 is the letter itself, then its teams. */
    var popupChoice: Int? = null
        private set

    private var trailing: TrailingWord? = null

    val rhymes: List<String>
        get() = trailing?.takeIf { settings.rhymes }?.let { WordFamilies.rhymes(it.word, RHYME_SLOTS) }.orEmpty()

    val popupChoices: List<String>
        get() = popupLetter?.let { listOf(it.toString()) + Phonograms.teams(it) }.orEmpty()

    fun rows(globe: Boolean): List<List<RowKey>> {
        val top =
            if (layer == KeyLayer.LETTERS) KeyboardRows.letters(settings.order, settings.capitalsWithShift)
            else KeyboardRows.numbers(settings.order)
        return top + listOf(KeyboardRows.bottom(globe, field.kind))
    }

    /**
     * Fits the keyboard to a field: numbers open on 123, anything else on the letters. Apps also restart the field
     * they are in, sometimes on every key, so a [restarting] field of the same kind keeps the layer and shift.
     */
    fun fit(field: FieldTraits, restarting: Boolean = false) {
        val same = restarting && field.kind == this.field.kind && field.secret == this.field.secret
        this.field = field
        if (!same) {
            layer = if (field.kind == FieldKind.NUMBER) KeyLayer.NUMBERS else KeyLayer.LETTERS
            letGoOfShift()
            trackpad = false
            closePopup()
        }
        refresh()
    }

    /** Re-reads the text before the cursor. Never in a password field: the strip would show it. */
    fun refresh() {
        trailing = if (field.secret) null else TrailingWord.before(host.textBeforeCursor())
        onChange()
    }

    fun label(letter: Char): String = (if (shifted) letter.uppercaseChar() else letter).toString()

    fun tap(letter: Char) = type(label(letter))

    /** Types a letter or a team as it is, and a single shift lets go. */
    fun type(text: String) {
        host.click()
        host.insert(text)
        if (!capsLock) shifted = false
        closePopup()
        refresh()
    }

    /** Opens the letter's phonograms. False when there are none: then lifting types the letter like any tap. */
    fun hold(letter: Char): Boolean {
        if (!settings.phonograms || layer != KeyLayer.LETTERS) return false
        val key = label(letter).single()
        if (Phonograms.teams(key).isEmpty()) return false
        popupLetter = key
        popupChoice = 0
        onChange()
        return true
    }

    fun choose(choice: Int?) {
        if (popupLetter == null || choice == popupChoice) return
        popupChoice = choice?.takeIf { it in popupChoices.indices }
        onChange()
    }

    /** The finger lifted: types the choice under it. Lifted away from them all, the popup stays to be tapped. */
    fun liftFromPopup() {
        popupChoice?.let(::pick)
    }

    fun pick(choice: Int) {
        popupChoices.getOrNull(choice)?.let(::type)
    }

    fun closePopup() {
        popupLetter = null
        popupChoice = null
        onChange()
    }

    /** One tap turns shift on for one letter; a second within [CAPS_LOCK_WINDOW] locks it; a tap while on lets go. */
    fun tapShift(now: Long) {
        host.click()
        closePopup()
        if (!settings.capitalsWithShift) return
        val since = shiftedAt?.let { now - it }
        if (!capsLock && shifted && since != null && since in 0 until CAPS_LOCK_WINDOW) {
            capsLock = true
        } else if (shifted) {
            letGoOfShift()
        } else {
            shifted = true
            shiftedAt = now
        }
        onChange()
    }

    private fun letGoOfShift() {
        shifted = false
        capsLock = false
        shiftedAt = null
    }

    fun tapDelete() = edit { host.deleteBackward() }

    fun tapSpace() = edit { host.insert(" ") }

    fun tapReturn() = edit { host.enter() }

    /** Digits and punctuation. */
    fun tap(symbol: String) = edit {
        host.insert(if (field.smartQuotes) SmartQuotes.curl(symbol, host.textBeforeCursor()) else symbol)
    }

    /** Swaps the word before the cursor for a rhyme, keeping its spaces and its capital. */
    fun swap(rhyme: String) {
        val old = trailing ?: return
        val word = if (old.word.first().isUpperCase()) rhyme.capitalized() else rhyme
        edit { host.replaceBefore(old.deleteCount, word + " ".repeat(old.trailingSpaces)) }
    }

    private inline fun edit(change: () -> Unit) {
        host.click()
        closePopup()
        change()
        refresh()
    }

    fun toggleLayer() {
        host.click()
        layer = if (layer == KeyLayer.LETTERS) KeyLayer.NUMBERS else KeyLayer.LETTERS
        // Caps lock holds across 123 and back; a single shift lets go.
        if (!capsLock) shifted = false
        closePopup()
    }

    fun beginTrackpad() {
        host.click()
        trackpad = true
        closePopup()
    }

    fun moveCursor(offset: Int) {
        if (trackpad && offset != 0) host.moveCursor(offset)
    }

    fun endTrackpad() {
        trackpad = false
        refresh()
    }

    companion object {
        const val RHYME_SLOTS = 3
        const val CAPS_LOCK_WINDOW = 350L
    }
}
