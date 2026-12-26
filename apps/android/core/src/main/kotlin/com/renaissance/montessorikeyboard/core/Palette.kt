package com.renaissance.montessorikeyboard.core

/**
 * Maple in light mode, walnut in dark, as 0xAARRGGBB. The values are the iOS app's (`Theme.swift`); `ParityTest`
 * fails if the two drift.
 */
class Palette(
    val tray: Int,
    val trayEdge: Int,
    val systemBand: Int,
    val tileTop: Int,
    val tileBottom: Int,
    val tileEdge: Int,
    val tileHighlight: Int,
    val tilePressed: Int,
    val keyTop: Int,
    val keyBottom: Int,
    val keyEdge: Int,
    val keyInk: Int,
    val vowel: Int,
    val consonant: Int,
    val shadow: Int,
    val liftShadow: Int,
    val popup: Int,
    val popupShadow: Int,
    val stripLine: Int,
    val chipTop: Int,
    val ink: Int,
) {
    fun color(kind: LetterKind): Int = if (kind == LetterKind.VOWEL) vowel else consonant

    companion object {
        val maple =
            Palette(
                tray = argb(0xEADBC0),
                trayEdge = argb(0xC9A97A),
                systemBand = argb(0xD2D4DA),
                tileTop = argb(0xF8E7C9),
                tileBottom = argb(0xF0D8B0),
                tileEdge = argb(0xCDAA78),
                tileHighlight = argb(0xFFFFFF, 0.7),
                tilePressed = argb(0xFFF7E8),
                keyTop = argb(0xEDCFA3),
                keyBottom = argb(0xE2BD88),
                keyEdge = argb(0xBF9862),
                keyInk = argb(0x3A2C1E),
                vowel = argb(0x1650B0),
                consonant = argb(0xB3141A),
                shadow = argb(0x543412, 0.22),
                liftShadow = argb(0x543412, 0.28),
                popup = argb(0xD9BF93),
                popupShadow = argb(0x3C240A, 0.28),
                stripLine = argb(0x785428, 0.14),
                chipTop = argb(0xFBF1DF),
                ink = argb(0x2B2118),
            )

        val walnut =
            Palette(
                tray = argb(0x2A1D15),
                trayEdge = argb(0x3B2A1E),
                systemBand = argb(0x202020),
                tileTop = argb(0x6E4C34),
                tileBottom = argb(0x5C3F2B),
                tileEdge = argb(0x36241A),
                tileHighlight = argb(0xFFEBD2, 0.14),
                tilePressed = argb(0x8A6648),
                keyTop = argb(0x4C3526),
                keyBottom = argb(0x402C1F),
                keyEdge = argb(0x24170F),
                keyInk = argb(0xEADFCB),
                vowel = argb(0x86BEFF),
                consonant = argb(0xFF8F80),
                shadow = argb(0x000000, 0.45),
                liftShadow = argb(0x000000, 0.5),
                popup = argb(0x1E140E),
                popupShadow = argb(0x000000, 0.55),
                stripLine = argb(0xF1E6D4, 0.14),
                chipTop = argb(0x6E4C34),
                ink = argb(0xF1E6D4),
            )

        private fun argb(rgb: Int, opacity: Double = 1.0): Int = (Math.round(opacity * 255).toInt() shl 24) or rgb
    }
}
