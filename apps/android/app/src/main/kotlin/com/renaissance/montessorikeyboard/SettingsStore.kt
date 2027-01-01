package com.renaissance.montessorikeyboard

import android.content.Context
import android.content.SharedPreferences
import com.renaissance.montessorikeyboard.core.KeyOrder
import com.renaissance.montessorikeyboard.core.KeyboardSettings

/** The grown-up's choices. The app and the keyboard are one process on Android, so both read the same file. */
class SettingsStore(context: Context) {
    val preferences: SharedPreferences = context.getSharedPreferences("keyboard", Context.MODE_PRIVATE)

    fun load(): KeyboardSettings {
        val defaults = KeyboardSettings()
        return KeyboardSettings(
            order = if (preferences.getBoolean(QWERTY, false)) KeyOrder.QWERTY else KeyOrder.ABC,
            cursive = preferences.getBoolean(CURSIVE, defaults.cursive),
            capitalsWithShift = preferences.getBoolean(CAPITALS, defaults.capitalsWithShift),
            phonograms = preferences.getBoolean(PHONOGRAMS, defaults.phonograms),
            rhymes = preferences.getBoolean(RHYMES, defaults.rhymes),
            beads = preferences.getBoolean(BEADS, defaults.beads),
            keyClicks = preferences.getBoolean(KEY_CLICKS, defaults.keyClicks),
        )
    }

    companion object {
        const val QWERTY = "qwerty"
        const val CURSIVE = "cursive"
        const val CAPITALS = "capitals"
        const val PHONOGRAMS = "phonograms"
        const val RHYMES = "rhymes"
        const val BEADS = "beads"
        const val KEY_CLICKS = "keyClicks"
    }
}
