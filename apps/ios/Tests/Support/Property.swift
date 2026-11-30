/// A small, seeded random source for property tests: the same seed draws the same cases, so a failure reproduces.
/// SplitMix64, as in Java's SplittableRandom.
struct Seeded: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Runs `body` on `cases` random draws from a fixed seed. Each draw gets its own generator, seeded from the case
/// number, so the message on a failing case names the seed that brings it back.
func forAll(
    _ cases: Int = 300, seed: UInt64 = 0x4D4B_4559, _ body: (_ random: inout Seeded, _ seed: UInt64) throws -> Void
) rethrows {
    for index in 0..<UInt64(cases) {
        let caseSeed = seed &+ index &* 0x9E37_79B9
        var random = Seeded(seed: caseSeed)
        try body(&random, caseSeed)
    }
}

/// Two widths or positions are the same to within a hundredth of a point.
func near(_ a: Double, _ b: Double, within tolerance: Double = 0.01) -> Bool {
    abs(a - b) <= tolerance
}
