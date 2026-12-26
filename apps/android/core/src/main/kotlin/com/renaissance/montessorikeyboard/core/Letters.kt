package com.renaissance.montessorikeyboard.core

/** The order the letter tiles sit in. ABC is how the moveable alphabet box is laid out. */
enum class KeyOrder(val rows: List<String>) {
    ABC(listOf("abcdefghij", "klmnopqrs", "tuvwxyz")),
    QWERTY(listOf("qwertyuiop", "asdfghjkl", "zxcvbnm")),
}

/** Blue or red, as on the classroom tiles: the five vowels blue, everything else red, "y" included. */
enum class LetterKind {
    VOWEL,
    CONSONANT;

    companion object {
        fun of(letter: Char): LetterKind = if (letter.lowercaseChar() in "aeiou") VOWEL else CONSONANT
    }
}

/** The letter teams a child meets after the single sounds. Holding a tile shows the ones that start with it. */
object Phonograms {
    val byLetter: Map<Char, List<String>> =
        mapOf(
            'a' to listOf("ai", "ay", "ar", "au", "aw"),
            'c' to listOf("ch", "ck"),
            'e' to listOf("ee", "ea", "er", "ew"),
            'g' to listOf("gh"),
            'i' to listOf("igh", "ir", "ie"),
            'k' to listOf("kn"),
            'n' to listOf("ng", "nk"),
            'o' to listOf("oa", "oo", "or", "ou", "ow", "oi", "oy"),
            'p' to listOf("ph"),
            'q' to listOf("qu"),
            's' to listOf("sh"),
            't' to listOf("th", "tch"),
            'u' to listOf("ur", "ue"),
            'w' to listOf("wh", "wr"),
        )

    /** The teams for a tile, or none. A capital gets capitalized teams. */
    fun teams(letter: Char): List<String> {
        val teams = byLetter[letter.lowercaseChar()].orEmpty()
        return if (letter.isUpperCase()) teams.map { it.capitalized() } else teams
    }
}

internal fun String.capitalized(): String = replaceFirstChar { it.uppercaseChar() }
