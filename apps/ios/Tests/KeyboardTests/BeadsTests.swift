import MontessoriCore
import SwiftUI
import Testing

@testable import MontessoriUI

/// A digit's beads are one shape (ENG-3973): a grid of circles made the 123 layer slow to open. Each digit still has
/// that many beads, apart from each other and inside the room its marks are given.
struct BeadsTests {
    @Test(arguments: 1...9, [1, 1.3] as [CGFloat])
    func `a digit has that many beads, inside its room`(digit: Int, scale: CGFloat) {
        let room = CGRect(
            x: 0, y: 0, width: Beads.width(of: digit) * scale,
            height: NumberStyle.beads.marksHeight(for: digit) * scale)
        let path = Beads(count: digit, scale: scale).path(in: room)
        var beads = 0
        path.forEach { element in
            if case .move = element { beads += 1 }
        }
        #expect(beads == digit)
        #expect(room.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingRect))
        #expect(abs(path.boundingRect.width - room.width) < 0.01)
        #expect(abs(path.boundingRect.height - room.height) < 0.01)
    }
}
