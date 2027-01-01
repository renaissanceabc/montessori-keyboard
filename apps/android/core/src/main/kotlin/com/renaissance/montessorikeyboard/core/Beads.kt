package com.renaissance.montessorikeyboard.core

/** The bead stair: each number from 1 to 9 has its own color of bead bar in a Montessori classroom. */
object BeadStair {
    /** 0xRRGGBB for 1 through 9. Index 0 is unused, so `colors[n]` reads naturally. */
    val colors: IntArray =
        intArrayOf(
            0x000000,
            0xD2232A, // 1 red
            0x2E9B45, // 2 green
            0xEE86AE, // 3 pink
            0xF2C318, // 4 yellow
            0x6DBFE8, // 5 light blue
            0x8E5BB5, // 6 purple
            0xE9E2D2, // 7 white
            0x8A5A2E, // 8 brown
            0x1E3A8A, // 9 dark blue
        )

    /** The thin rim on the seven's white beads, so they don't vanish on a pale maple tile. */
    const val SEVEN_RIM = 0xBFAF98

    const val BEAD_SIZE = 4.0
    const val BEAD_GAP = 1.5
    const val BEADS_PER_ROW = 5

    /** The room every digit keeps under its numeral, so 0, which has no beads, sits level with 1 to 9. */
    const val ROOM_UNDER_NUMERAL = 2 * BEAD_SIZE + BEAD_GAP

    /** Each bead's top left corner, with x measured from the digit's center line and y from the first row. */
    fun beads(digit: Int): List<Pair<Double, Double>> {
        if (digit !in 1..9) return emptyList()
        val columns = minOf(digit, BEADS_PER_ROW)
        val left = -(columns * BEAD_SIZE + (columns - 1) * BEAD_GAP) / 2
        val step = BEAD_SIZE + BEAD_GAP
        return (0 until digit).map { left + it % BEADS_PER_ROW * step to it / BEADS_PER_ROW * step }
    }
}
