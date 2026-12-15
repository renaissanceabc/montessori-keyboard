import AVFoundation
import MontessoriCore

/// Says a letter's sound ("a" as in apple), a phonogram, or a whole word. Nothing leaves the device:
/// AVSpeechSynthesizer runs on the phone's own voices.
///
/// Speech runs on its own queue, never the main thread: starting and stopping the synthesizer and looking up the
/// voice can take tens of milliseconds (much more for the first word), and on the main thread that was time the next
/// key waited before it could even light up.
final class LetterSpeech: @unchecked Sendable {
    /// One synthesizer for the whole process, however many keyboards (the app's preview and Pad, every test) exist.
    static let shared = LetterSpeech()

    /// Everything below is touched only on this queue.
    private let queue = DispatchQueue(label: "com.renaissance.montessorikeyboard.speech", qos: .userInitiated)
    private var synthesizer: AVSpeechSynthesizer?
    private var voice: AVSpeechSynthesisVoice?

    private init() {}

    /// Loads the synthesizer and voice ahead of time, off the main thread, so the first letter isn't the slow one.
    func warmUp() {
        queue.async { [self] in _ = ready() }
    }

    func say(_ text: String, useIPA: Bool) {
        queue.async { [self] in
            let (synthesizer, voice) = ready()
            let utterance: AVSpeechUtterance
            if useIPA, let ipa = LetterSounds.ipa(for: text) {
                let attributed = NSMutableAttributedString(string: text)
                attributed.addAttribute(
                    NSAttributedString.Key(AVSpeechSynthesisIPANotationAttribute),
                    value: ipa,
                    range: NSRange(location: 0, length: attributed.length)
                )
                utterance = AVSpeechUtterance(attributedString: attributed)
            } else {
                utterance = AVSpeechUtterance(string: text)
            }
            utterance.voice = voice
            utterance.rate = 0.42
            if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
            synthesizer.speak(utterance)
        }
    }

    /// The synthesizer and voice, made once. Call only on `queue`.
    private func ready() -> (AVSpeechSynthesizer, AVSpeechSynthesisVoice?) {
        if let synthesizer { return (synthesizer, voice) }
        let made = AVSpeechSynthesizer()
        synthesizer = made
        voice = AVSpeechSynthesisVoice(language: "en-US")
        return (made, voice)
    }
}
