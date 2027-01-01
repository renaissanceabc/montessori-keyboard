package com.renaissance.montessorikeyboard.core

/**
 * Rhyming words that share an ending ("-at": bat, cat, hat). The strip offers them to swap in for the word just typed.
 * The tables are the iOS app's (`WordFamilies.swift`); `ParityTest` fails if the two drift.
 */
object WordFamilies {
    /** The ending always says the same sound, so any word of consonants and that ending belongs. */
    val families: Map<String, List<String>> =
        table(
            "ab" to "cab dab jab lab tab",
            "ad" to "bad dad had mad pad sad",
            "ag" to "bag rag tag wag",
            "am" to "ham jam ram yam",
            "an" to "can fan man pan ran van",
            "ap" to "cap lap map nap tap",
            "at" to "bat cat hat mat rat sat",
            "ed" to "bed fed led red wed",
            "eg" to "beg keg leg peg",
            "en" to "hen men pen ten",
            "et" to "jet net pet vet wet",
            "ib" to "bib fib rib",
            "id" to "bid did hid kid lid",
            "ig" to "big dig fig pig wig",
            "in" to "bin fin pin tin win",
            "ip" to "dip hip lip rip sip tip zip",
            "it" to "bit fit hit kit pit sit",
            "ob" to "cob job mob rob sob",
            "og" to "dog fog hog jog log",
            "op" to "hop mop pop top",
            "ot" to "cot dot got hot lot pot",
            "ug" to "bug dug hug jug mug rug",
            "un" to "bun fun run sun",
            "ut" to "cut hut nut rut",
            "ack" to "back pack sack snack black track stack",
            "ail" to "mail nail pail sail tail snail trail",
            "ain" to "rain pain main train brain chain drain",
            "ake" to "cake bake lake make take snake shake",
            "all" to "ball call fall hall tall wall small",
            "ame" to "game came name same tame flame frame",
            "ank" to "bank tank thank drank blank plank",
            "ark" to "park bark dark mark shark spark",
            "ate" to "gate late date plate skate crate",
            "ay" to "day play say way hay may pay stay gray",
            "ee" to "bee see tree three knee glee",
            "ell" to "bell fell sell tell well yell shell smell spell",
            "est" to "best nest rest test vest west chest",
            "ice" to "ice mice nice rice dice slice twice",
            "ick" to "kick lick pick sick chick stick brick trick",
            "ide" to "hide ride side wide tide slide",
            "ight" to "light night right sight tight bright fight",
            "ike" to "bike like hike spike",
            "ill" to "hill fill will pill still spill chill grill",
            "ine" to "line nine fine mine pine vine shine",
            "ing" to "king ring sing wing swing thing bring spring string",
            "ink" to "ink pink sink wink drink think blink",
            "ish" to "dish fish wish swish",
            "ite" to "bite kite white write site",
            "ock" to "lock rock sock dock block clock knock",
            "oke" to "joke poke woke smoke broke spoke",
            "old" to "old cold gold hold told bold fold",
            "oo" to "zoo moo boo too",
            "ook" to "book cook look hook took shook",
            "ool" to "cool pool tool school drool",
            "oon" to "moon soon noon spoon",
            "oat" to "boat coat goat float",
            "ope" to "hope rope slope scope",
            "ound" to "round sound found ground pound hound",
            "out" to "out shout scout spout trout snout",
            "oy" to "boy toy joy soy",
            "uck" to "duck luck tuck truck stuck cluck",
            "ump" to "jump bump dump lump pump stump",
            "ust" to "dust must rust just trust",
            "y" to "my by fly cry dry sky try why shy spy",
        )

    /** The ending says different sounds in different words (cow, snow), so only these words belong. */
    val listed: Map<String, List<String>> =
        table(
            "ar" to "car bar far jar star tar",
            "ash" to "cash dash rash crash flash splash trash",
            "ave" to "cave gave save wave brave",
            "ear" to "ear dear fear hear near year gear clear",
            "eat" to "eat beat heat meat neat seat treat wheat",
            "o" to "go no so",
            "oe" to "toe doe hoe foe woe",
            "one" to "bone cone zone tone stone phone",
            "ow_cow" to "cow how now wow bow brow plow chow",
            "ow_snow" to "snow grow show low row slow blow glow flow crow throw know",
            "own" to "down town gown brown clown crown frown",
            "ush" to "rush hush mush brush crush blush",
        )

    /** Words spelled like a family word that don't rhyme with it: "what" isn't "cat". */
    val unlike: Set<String> = setOf("what", "put", "shall", "swan", "swap", "swat", "wool")

    private val all = families + listed

    /** Each family word's family, read before the endings so listed words find their own group. */
    private val member: Map<String, String> =
        buildMap { all.forEach { (family, words) -> words.forEach { putIfAbsent(it, family) } } }

    fun family(word: String): String? {
        val lower = word.lowercase()
        if (lower.length < 2 || lower in unlike) return null
        return member[lower]
            ?: families.keys
                .filter { lower.endsWith(it) && isOnset(lower.dropLast(it.length)) }
                .maxByOrNull { it.length }
    }

    /** Letters that can start a family word: consonants only. */
    private fun isOnset(letters: String) = letters.all { it.isLetter() && LetterKind.of(it) == LetterKind.CONSONANT }

    /** Other words in the family, without the word itself. */
    fun rhymes(word: String, limit: Int): List<String> {
        val lower = word.lowercase()
        return all[family(word)].orEmpty().filter { it != lower }.take(limit)
    }

    private fun table(vararg rows: Pair<String, String>) = rows.associate { (ending, words) -> ending to words.split(" ") }
}

/** The word just before the cursor, and how many spaces follow it. */
data class TrailingWord(val word: String, val trailingSpaces: Int) {
    /** How many characters to delete to remove the word and the spaces after it. */
    val deleteCount: Int
        get() = word.length + trailingSpaces

    companion object {
        fun before(text: String): TrailingWord? {
            val rest = text.trimEnd(' ')
            val word = rest.takeLastWhile { it.isLetter() }
            return if (word.isEmpty()) null else TrailingWord(word, text.length - rest.length)
        }
    }
}
