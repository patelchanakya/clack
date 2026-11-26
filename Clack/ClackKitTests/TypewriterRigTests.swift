import Testing
import UIKit
@testable import ClackKit

@MainActor
struct TypewriterRigTests {
    private func view(_ theme: ThemeID) -> KeyboardView {
        let e = KeyboardEngine(target: TextTarget(insert: { _ in }, deleteBackward: {}, contextBefore: { "" },
                                                  autocapitalization: { .sentences }, returnKeyType: { .default }),
                               theme: theme)
        e.view.frame = CGRect(x: 0, y: 0, width: 402, height: KeyboardView.height(forWidth: 402))
        e.view.layoutIfNeeded()
        return e.view
    }

    @Test func everyPartIsBundled() {
        #expect(TypewriterRig.missingParts.isEmpty)
    }

    @Test func everyLetterDrivesItsOwnBar() throws {
        let v = view(.typewriter)
        let rig = try #require(v.currentRig as? TypewriterRig)
        for page in v.allPages {
            var seen = Set<Int>()
            for k in page.keys {
                guard case .char = k.spec.kind else { #expect(rig.bar(for: k) == nil); continue }
                let b = try #require(rig.bar(for: k))
                #expect((0..<26).contains(b))
                #expect(seen.insert(b).inserted, "two keys share bar \(b)")
            }
        }
    }

    /// Levers run as straight back as they can: a key gets the nearest free bar.
    @Test func barsAreNearestFree() {
        let bars: [CGFloat] = [10, 20, 30, 40]
        #expect(TypewriterRig.assignBars(keys: [(21, 0), (9, 0), (39, 0)], bars: bars) == [1, 0, 3])
        // the front row claims first; the row behind takes what is left nearest
        #expect(TypewriterRig.assignBars(keys: [(22, 1), (20, 0)], bars: bars) == [2, 1])
    }

    @Test func onlyTheTypewriterHasARig() {
        #expect(view(.mechanical).currentRig == nil)
    }

    @Test func detailsDefaultToEverything() {
        #expect(TypewriterRig.details == .all)
        #expect(TypewriterDetails.all.contains([.levers, .bell, .carriage, .keyTilt, .releaseBounce]))
    }
}
