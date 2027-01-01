package com.renaissance.montessorikeyboard.core

/** Every choice a grown-up makes in the app. */
data class KeyboardSettings(
    val order: KeyOrder = KeyOrder.ABC,
    val cursive: Boolean = false,
    val capitalsWithShift: Boolean = false,
    val phonograms: Boolean = true,
    val rhymes: Boolean = true,
    val beads: Boolean = true,
    val keyClicks: Boolean = true,
)
