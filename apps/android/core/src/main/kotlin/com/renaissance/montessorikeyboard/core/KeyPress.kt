package com.renaissance.montessorikeyboard.core

/** One finger's press on a key, apart from touches and timers: down, maybe held, then lifted or cancelled. */
class KeyPress(private val repeats: Boolean) {
    enum class Release {
        /** Types the key: a plain press. */
        TAP,

        /** Ends a hold: the popup takes the choice under the finger, or the cursor stops moving. */
        LIFT,

        /** Nothing more: a repeating key already typed, or the press was cancelled. */
        NONE,
    }

    var active = true
        private set

    var held = false
        private set

    fun hold() {
        if (active) held = true
    }

    fun end(): Release {
        if (!active) return Release.NONE
        active = false
        return if (repeats) Release.NONE else if (held) Release.LIFT else Release.TAP
    }

    fun cancel() {
        active = false
    }
}
