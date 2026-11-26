import Testing
import UIKit
@testable import ClackKit

@MainActor
struct ArcadeTests {
    /// Every arcade image is bundled: the renderer doesn't fall back to the Typewriter.
    @Test func rendererLoads() {
        #expect(KeyRenderer.shared(.arcade).theme == .arcade)
    }

    @Test func rowColoursAndSpecialKeys() {
        let r = KeyRenderer.shared(.arcade)
        #expect(r.capAsset(for: .c("q"), row: 0) == "ar_blue")
        #expect(r.capAsset(for: .c("a"), row: 1) == "ar_yellow")
        #expect(r.capAsset(for: .c("z"), row: 2) == "ar_green")
        #expect(r.capAsset(for: KeySpec(kind: .delete, width: 1.5)) == "ar_red")
        #expect(r.capAsset(for: KeySpec(kind: .ret, width: 2.5)) == "ar_start")
        #expect(r.capAsset(for: KeySpec(kind: .space, width: 5)) == "ar_bar")
        #expect(r.capAsset(for: KeySpec(kind: .shift, width: 1.5)) == "ar_white")
    }

    /// Lit keys carry LED images; other themes don't.
    @Test func litImages() {
        let a = KeyRenderer.shared(.arcade).keyImages(for: .c("q"), unit: 17, screenScale: 3)
        #expect(a.litUp != nil && a.litDown != nil)
        let t = KeyRenderer.shared(.typewriter).keyImages(for: .c("q"), unit: 17, screenScale: 3)
        #expect(t.litUp == nil)
    }

    @Test func detailFlags() {
        #expect(ArcadeDetail.parse(off: nil) == .all)
        #expect(ArcadeDetail.parse(off: "") == .all)
        let d = ArcadeDetail.parse(off: "plexi, bolts,nonsense")
        #expect(!d.contains(.plexi) && !d.contains(.bolts))
        #expect(d.contains(.led) && d.contains(.credits))
    }

    /// The panel is installed for the arcade and removed when the theme changes.
    @Test func panelFollowsTheme() {
        let v = KeyboardView(width: 402)
        v.configure(page: .letters, showGlobe: false) { _ in ("a", nil) }
        v.setRenderer(.shared(.arcade))
        v.layoutIfNeeded()
        v.setRenderer(.shared(.typewriter))
        v.layoutIfNeeded()
        // same views as a keyboard that was never arcade: the panel's two layers are gone
        let fresh = KeyboardView(width: 402)
        fresh.configure(page: .letters, showGlobe: false) { _ in ("a", nil) }
        fresh.setRenderer(.shared(.typewriter))
        fresh.layoutIfNeeded()
        #expect(v.subviews.count == fresh.subviews.count)
    }
}
