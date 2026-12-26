package com.renaissance.montessorikeyboard.core

/** What kind of text the field takes. */
enum class FieldKind(val bottomMarks: List<String>) {
    TEXT(emptyList()),

    /** Digits only (a number, phone or date field): the keyboard opens on 123. */
    NUMBER(emptyList()),

    /** An email address: @ and . sit beside space. */
    EMAIL(listOf("@", ".")),

    /** A web address: / and . sit beside space. */
    WEB(listOf("/", ".")),
}

/** What return does in this field, shown as an icon, since many children can't read yet. */
enum class ReturnLook(val label: String) {
    NEWLINE("Return"),
    SEARCH("Search"),
    SEND("Send"),
    GO("Go"),
    DONE("Done"),
}

/**
 * The parts of the field being typed into that change the keyboard.
 *
 * [secret] has no twin on iOS, where the system's own keyboard takes over in password fields. On Android ours stays
 * up, so the strip must not read the password back as rhymes.
 */
data class FieldTraits(
    val kind: FieldKind = FieldKind.TEXT,
    val returnLook: ReturnLook = ReturnLook.NEWLINE,
    val secret: Boolean = false,
) {
    /** Never in number, email, web or password fields, where a curly mark would break what's typed. */
    val smartQuotes: Boolean
        get() = kind == FieldKind.TEXT && !secret
}

/** A straight ' or " becomes curly: opening at the start or after a space or bracket, closing anywhere else. */
object SmartQuotes {
    fun curl(mark: String, before: String): String {
        val last = before.lastOrNull()
        val opens = last == null || last.isWhitespace() || last in "([{“‘"
        return when (mark) {
            "'" -> if (opens) "‘" else "’"
            "\"" -> if (opens) "“" else "”"
            else -> mark
        }
    }
}
