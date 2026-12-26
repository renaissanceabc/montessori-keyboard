import MontessoriCore
import Observation
import SwiftUI
import UIKit

/// What the keyboard does to the text it types into. The extension wires these to its text document proxy;
/// the app's preview and Pad wire them to a string.
@MainActor
public struct KeyboardHost {
    public var insert: (String) -> Void
    public var deleteBackward: () -> Void
    /// The text just before the cursor (the proxy only gives a few words; that's all the strip needs).
    public var textBeforeCursor: () -> String
    /// Whether text is selected. Then the next delete takes the selection, not the letter before it, so the strip
    /// can't change the word.
    public var hasSelection: () -> Bool
    /// Set only when the system wants the keyboard to show its own globe key.
    public var nextKeyboard: (() -> Void)?
    /// Hands the globe key's touch area to the system, so a tap moves to the next keyboard and a hold lists them all
    /// (`UIInputViewController.handleInputModeList(from:with:)`). Without it, a tap calls `nextKeyboard`.
    public var attachGlobe: ((UIControl) -> Void)?
    /// Hides the keyboard: set only on iPad, where Apple's keyboard has a key for it.
    public var dismiss: (() -> Void)?
    /// Moves the cursor this many characters, back when negative. Set only where the cursor can move (the keyboard
    /// extension); without it, holding space does nothing more than a tap.
    public var moveCursor: ((Int) -> Void)?
    /// A key click, through whatever the host is allowed to play.
    public var click: () -> Void
    /// Whether speech may play (a keyboard needs Full Access for it).
    public var canSpeak: Bool

    public init(
        insert: @escaping (String) -> Void,
        deleteBackward: @escaping () -> Void,
        textBeforeCursor: @escaping () -> String,
        hasSelection: @escaping () -> Bool = { false },
        nextKeyboard: (() -> Void)? = nil,
        attachGlobe: ((UIControl) -> Void)? = nil,
        dismiss: (() -> Void)? = nil,
        moveCursor: ((Int) -> Void)? = nil,
        click: @escaping () -> Void = {},
        canSpeak: Bool = true
    ) {
        self.insert = insert
        self.deleteBackward = deleteBackward
        self.textBeforeCursor = textBeforeCursor
        self.hasSelection = hasSelection
        self.nextKeyboard = nextKeyboard
        self.attachGlobe = attachGlobe
        self.dismiss = dismiss
        self.moveCursor = moveCursor
        self.click = click
        self.canSpeak = canSpeak
    }

    /// A host that types into a string binding, for the app's preview and Pad.
    public static func text(_ text: Binding<String>, click: @escaping () -> Void = {}) -> KeyboardHost {
        KeyboardHost(
            insert: { text.wrappedValue += $0 },
            deleteBackward: { if !text.wrappedValue.isEmpty { text.wrappedValue.removeLast() } },
            textBeforeCursor: { text.wrappedValue },
            click: click
        )
    }
}

public enum KeyLayer: Sendable {
    case letters
    case numbers
}

/// The keyboard's state: which layer, shift, the phonogram tray and the strip. Views read it; taps go through it.
@MainActor
@Observable
public final class KeyboardModel {
    public var settings: KeyboardSettings {
        didSet {
            // A setting can change under the keyboard (the Settings preview, or the app between two showings), so
            // drop any state the new settings no longer allow.
            if !settings.capitalsWithShift {
                shifted = false
                capsLock = false
            }
            if settings.sentenceCapitals != oldValue.sentenceCapitals
                || settings.capitalsWithShift != oldValue.capitalsWithShift
            {
                capitalizeSentence()
            }
            // An open popup may hold capitals, so it goes with them.
            let capitalsWentOff = oldValue.capitalsWithShift && !settings.capitalsWithShift
            if !settings.phonograms || settings.order != oldValue.order || capitalsWentOff { closeTray() }
            if settings.strip != .letters { letGoOfLetter() }
        }
    }
    @ObservationIgnored public var host: KeyboardHost
    public private(set) var layer: KeyLayer = .letters
    public private(set) var shifted = false
    /// Shift is on because a sentence starts here, not because it was tapped, so it goes off when the cursor leaves.
    @ObservationIgnored private var autoShifted = false
    /// Shift tapped twice quickly: capitals until shift is tapped again, as on Apple's keyboard.
    public private(set) var capsLock = false
    /// When shift last turned on, so a second tap soon after locks it.
    @ObservationIgnored private var shiftedAt: TimeInterval?
    /// How soon the second tap must come to lock capitals.
    public static let capsLockWindow: TimeInterval = 0.35
    /// The field being typed into: its kind picks the layer the keyboard opens on and the marks beside space, and
    /// its return key type picks return's icon.
    public private(set) var field = FieldTraits()
    /// Space is held down and the finger moves the cursor, as on Apple's keyboard.
    public private(set) var trackpad = false
    /// The letter whose phonograms are showing, if the popup is open.
    public private(set) var trayLetter: Character?
    /// The held tile's frame in the keyboard's coordinate space, so the popup sits over it.
    public private(set) var trayAnchor: CGRect = .zero
    /// The popup choice under the finger: 0 is the letter itself, then its teams.
    public private(set) var trayChoice: Int?
    /// In the letters strip, the tile picked to be changed by the next letter typed: an index into `pieces`.
    public private(set) var selectedLetter: Int?
    /// The word `selectedLetter` was picked in. If the word before the cursor becomes another, the pick lets go.
    @ObservationIgnored private var selectedWord: String?
    /// The word before the cursor, refreshed after every key and whenever the host's text changes.
    public private(set) var trailing: TrailingWord?
    /// The whole number before the cursor, digit by digit, for the strip's place-value colors. Empty after a word.
    public private(set) var number: [PlaceValue.Digit] = []
    /// The word mat's tiles for `trailing`: a letter each, with a team picked from the popup kept as one tile.
    public private(set) var pieces: [String] = []
    /// The team just typed, so the next refresh makes it one tile.
    @ObservationIgnored private var typedTeam: WordPieces.Typed?
    /// The text before the cursor at the last refresh.
    @ObservationIgnored private var refreshedText: String?
    /// The same, but not blank while text is selected: what is typed next replaces the selection and follows this.
    @ObservationIgnored private var textBefore: String?

    /// The key now down has clicked, so typing it doesn't click again.
    @ObservationIgnored private var clicked = false

    @ObservationIgnored private let speech = LetterSpeech.shared

    public init(settings: KeyboardSettings, host: KeyboardHost) {
        self.settings = settings
        self.host = host
        refresh()
    }

    /// Fits the keyboard to the field it's typing into. When the field changes, a number field opens on 123 and any
    /// other on the letters, and shift lets go, as Apple's keyboard does.
    public func fit(to field: FieldTraits) {
        guard field != self.field else { return }
        let kindChanged = field.kind != self.field.kind
        self.field = field
        if kindChanged { startOver() }
        capitalizeSentence()
    }

    /// The keyboard is about to show. iOS can show the same keyboard again (the child closed it and tapped back into
    /// the text), and like Apple's it opens fresh rather than on whatever was left: 123, caps lock or an open popup.
    public func open(on field: FieldTraits) {
        self.field = field
        startOver()
        capitalizeSentence()
        letGoOfLetter()
        trackpad = false
        clicked = false
    }

    private func startOver() {
        layer = field.kind == .number ? .numbers : .letters
        closeTray()
        shifted = false
        capsLock = false
        shiftedAt = nil
    }

    /// Turns shift on where a sentence starts, and back off when the cursor is no longer there. A shift the child
    /// tapped, and caps lock, stay as they are.
    private func capitalizeSentence() {
        let starts =
            settings.capitalsWithShift && settings.sentenceCapitals && field.sentenceCapitals
            && SentenceStart.isNext(after: textBefore ?? "")
        if starts, !shifted {
            shifted = true
            autoShifted = true
            shiftedAt = nil
        } else if !starts, autoShifted {
            if !capsLock { shifted = false }
            autoShifted = false
        }
    }

    // MARK: What the strip shows

    /// The strip offers three rhymes at a time, each in its own slot.
    public static let rhymeSlots = 3

    public var rhymes: [String] {
        guard let trailing else { return [] }
        return WordFamilies.rhymes(for: trailing.word, limit: Self.rhymeSlots)
    }

    /// What the strip's slots hold: rhymes, or in Puzzle words the puzzle words that start like the word being typed
    /// when it has no rhymes. Never a word already finished with a space.
    public var stripWords: [String] {
        let rhymes = rhymes
        guard settings.strip == .puzzleWords, rhymes.isEmpty, let trailing, trailing.trailingSpaces == 0 else {
            return rhymes
        }
        return PuzzleWords.starting(with: trailing.word, limit: Self.rhymeSlots)
    }

    public var family: String? {
        trailing.flatMap { WordFamilies.family(of: $0.word) }
    }

    public var trayTeams: [String] {
        trayLetter.map { Phonograms.teams(for: $0, allCapitals: capsLock) } ?? []
    }

    /// The teams a letter tile offers right now, in the capitals it would type.
    public func teams(for letter: Character) -> [String] {
        Phonograms.teams(for: Character(label(for: letter)), allCapitals: capsLock)
    }

    /// What the popup offers: the held letter, then its teams.
    public var trayChoices: [String] {
        guard let trayLetter else { return [] }
        return [String(trayLetter)] + trayTeams
    }

    /// Re-reads the text before the cursor. Call when the host's text changes from outside the keyboard.
    public func refresh() {
        let before = host.textBeforeCursor()
        if before != textBefore {
            textBefore = before
            capitalizeSentence()
        }
        let text = host.hasSelection() ? "" : before
        // Each key refreshes, and so does the host's text change it causes: the second finds nothing new.
        guard text != refreshedText || typedTeam != nil else { return }
        refreshedText = text
        trailing = TrailingWord(before: text)
        number = PlaceValue.number(before: text)
        pieces = WordPieces.split(trailing?.word ?? "", keeping: pieces, typed: typedTeam)
        typedTeam = nil
        if selectedLetter != nil, trailing?.word != selectedWord { letGoOfLetter() }
    }

    // MARK: Keys

    /// A finger landed on a key: it clicks now, as Apple's keys do, not when the finger lifts and the key types.
    public func keyDown() {
        host.click()
        clicked = true
    }

    /// The click of whatever is being typed, unless its key clicked as the finger landed. What has no key under a
    /// finger (a popup choice, VoiceOver, a repeating delete) clicks here.
    private func click() {
        if clicked { clicked = false } else { host.click() }
    }

    /// The label a letter tile shows right now.
    public func label(for letter: Character) -> String {
        shifted ? letter.uppercased() : String(letter)
    }

    public func tap(letter: Character) {
        let typed = label(for: letter)
        click()
        if let index = selectedLetter, let trailing {
            replaceLetter(at: index, in: trailing, with: typed)
        } else {
            host.insert(typed)
        }
        say(typed)
        if !capsLock { shifted = false }
        closeTray()
        refresh()
    }

    /// Holding a tile opens its phonograms over it, when that's on and the letter has any. Returns whether it opened:
    /// when it didn't, the key types its letter on lift like any tap.
    @discardableResult
    public func hold(letter: Character, at anchor: CGRect = .zero) -> Bool {
        guard settings.phonograms, layer == .letters else { return false }
        let key = Character(label(for: letter))
        guard !Phonograms.teams(for: key).isEmpty else { return false }
        trayLetter = key
        trayAnchor = anchor
        trayChoice = 0
        clicked = false
        say(String(key))
        return true
    }

    /// The finger slid over a popup choice, or off them all.
    public func choose(_ index: Int?) {
        guard trayLetter != nil else { return }
        trayChoice = index.flatMap { trayChoices.indices.contains($0) ? $0 : nil }
    }

    /// The finger lifted: types the choice under it (the letter or a team) and closes the popup. Lifted away from
    /// every choice, the popup stays open so a child can tap one instead.
    public func liftFromTray() {
        guard trayLetter != nil else { return }
        guard let choice = trayChoice, trayChoices.indices.contains(choice) else { return }
        pick(choice)
    }

    /// Types a popup choice: 0 is the letter itself, then its teams.
    public func pick(_ choice: Int) {
        guard let letter = trayLetter else { return }
        let choices = trayChoices
        closeTray()
        guard choices.indices.contains(choice) else { return }
        if choice == 0 {
            tap(letter: Character(letter.lowercased()))
        } else {
            tap(team: choices[choice])
        }
    }

    public func tap(team: String) {
        click()
        if let index = selectedLetter, let trailing {
            typedTeam = WordPieces.Typed(team: team, offset: pieces.prefix(index).joined().count)
            replaceLetter(at: index, in: trailing, with: team)
        } else {
            // It joins the word before the cursor, or starts a new one after a space or a mark.
            let offset = trailing.map { $0.trailingSpaces == 0 ? $0.word.count : 0 } ?? 0
            typedTeam = WordPieces.Typed(team: team, offset: offset)
            host.insert(team)
        }
        say(team)
        closeTray()
        if !capsLock { shifted = false }
        refresh()
    }

    public func closeTray() {
        trayLetter = nil
        trayChoice = nil
    }

    /// One tap turns shift on for the next letter; a second within `capsLockWindow` locks it; a tap while on (or
    /// locked) turns it off. `time` is seconds on any steady clock, passed in so tests can tap at chosen moments.
    public func tapShift(at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        click()
        closeTray()
        guard settings.capitalsWithShift else { return }
        autoShifted = false
        if capsLock {
            capsLock = false
            shifted = false
            shiftedAt = nil
        } else if shifted, let shiftedAt, time - shiftedAt >= 0, time - shiftedAt < Self.capsLockWindow {
            capsLock = true
            self.shiftedAt = nil
        } else {
            shifted.toggle()
            shiftedAt = shifted ? time : nil
        }
    }

    /// Locks capitals in one step, for VoiceOver, Voice Control and Switch Control, which can't tap twice within
    /// `capsLockWindow`. Tapping shift lets go, as ever.
    public func lockCapitals() {
        guard settings.capitalsWithShift, !capsLock else { return }
        click()
        closeTray()
        shifted = true
        capsLock = true
        shiftedAt = nil
    }

    public func tapDelete() {
        click()
        closeTray()
        host.deleteBackward()
        refresh()
    }

    public func tapSpace() {
        click()
        closeTray()
        host.insert(" ")
        letGoOfLetter()
        refresh()
    }

    // MARK: Space as a trackpad

    /// Space was held: from here the finger moves the cursor instead of typing a space. Only where the host can move
    /// the cursor.
    public func beginTrackpad() {
        guard host.moveCursor != nil, !trackpad else { return }
        closeTray()
        letGoOfLetter()
        trackpad = true
        // Space clicked as the finger landed; this one says the hold took.
        clicked = false
        host.click()
    }

    /// The finger slid this many characters' worth along space.
    public func moveCursor(by offset: Int) {
        guard trackpad, offset != 0 else { return }
        host.moveCursor?(offset)
        refresh()
    }

    /// The finger lifted: back to typing.
    public func endTrackpad() {
        guard trackpad else { return }
        trackpad = false
        refresh()
    }

    public func tapReturn() {
        click()
        closeTray()
        host.insert("\n")
        letGoOfLetter()
        refresh()
    }

    public func toggleLayer() {
        click()
        layer = layer == .letters ? .numbers : .letters
        closeTray()
        // Caps lock holds across 123 and back, as on Apple's keyboard; a single shift lets go, unless a sentence
        // starts here.
        if !capsLock { shifted = false }
        capitalizeSentence()
    }

    /// Digits and punctuation on the 123 layer.
    public func tap(symbol: String) {
        click()
        closeTray()
        host.insert(field.smartQuotes ? SmartQuotes.curl(symbol, after: host.textBeforeCursor()) : symbol)
        if let digit = Int(symbol) { say(NumberWords.spell(digit), ipa: false) }
        refresh()
    }

    // MARK: Strip

    /// Swaps the word before the cursor for one from the strip, a rhyme or a puzzle word, keeping its spaces and its
    /// capitals.
    public func swap(to choice: String) {
        guard let trailing else { return }
        host.click()
        for _ in 0..<trailing.deleteCount { host.deleteBackward() }
        let word = trailing.matchingCase(choice)
        host.insert(word + String(repeating: " ", count: trailing.trailingSpaces))
        say(word, ipa: false)
        refresh()
    }

    /// Picks a letter in the strip's word; the next letter tile replaces it. Tapping it again lets go.
    public func select(letterAt index: Int) {
        host.click()
        guard settings.strip == .letters, selectedLetter != index, let trailing, pieces.indices.contains(index)
        else {
            letGoOfLetter()
            return
        }
        selectedLetter = index
        selectedWord = trailing.word
    }

    private func letGoOfLetter() {
        selectedLetter = nil
        selectedWord = nil
    }

    /// Replaces the picked tile (a letter, or a whole team) with what was typed.
    private func replaceLetter(at index: Int, in trailing: TrailingWord, with typed: String) {
        guard pieces.indices.contains(index) else { return }
        let start = pieces.prefix(index).joined().count
        let letters = Array(trailing.word)
        let after = String(letters[(start + pieces[index].count)...])
        for _ in 0..<(letters.count - start + trailing.trailingSpaces) { host.deleteBackward() }
        host.insert(typed + after + String(repeating: " ", count: trailing.trailingSpaces))
        letGoOfLetter()
    }

    // MARK: Sound

    private func say(_ text: String, ipa: Bool = true) {
        guard settings.letterSounds, host.canSpeak else { return }
        speech.say(text, useIPA: ipa)
    }

    /// Gets the voice ready before the first letter, when sounds can play.
    public func warmUpSpeech() {
        guard settings.letterSounds, host.canSpeak else { return }
        speech.warmUp()
    }
}
