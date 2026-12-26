import Testing

@testable import MontessoriCore

struct SentenceStartTests {
    @Test(arguments: ["", " ", "Hi. ", "Hi!  ", "Why? ", "Hi.\n", "hi\n", "\n ", "He said “go.” ", "(Yes.) ", "Wait… "])
    func `a sentence starts here`(text: String) {
        #expect(SentenceStart.isNext(after: text))
    }

    @Test(arguments: ["h", "hi", "hi ", "Hi.", "3.", "3.5", "a.m", "hi, ", "it’s ", "“", "” "])
    func `no sentence starts here`(text: String) {
        #expect(!SentenceStart.isNext(after: text))
    }
}
