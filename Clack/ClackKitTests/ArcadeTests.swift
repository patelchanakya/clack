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

    /// The deck has no hard bottom edge: it is solid mid-keyboard and clear on its last row,
    /// so it dissolves into iOS's globe/mic strip in light and dark mode.
    @Test func deckFadesAtBottom() {
        let size = CGSize(width: 402, height: 225)
        let img = ArcadePanel.drawDeck(size: size, scale: 1, unit: 20, firstRowTop: 30, detail: .all, bolt: nil)
        func alpha(_ x: Int, _ y: Int) -> CGFloat {
            var px = [UInt8](repeating: 0, count: 4)
            let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(img.cgImage!, in: CGRect(x: -x, y: -(img.cgImage!.height - 1 - y), width: img.cgImage!.width, height: img.cgImage!.height))
            return CGFloat(px[3]) / 255
        }
        #expect(alpha(200, 110) > 0.95)
        #expect(alpha(200, 224) < 0.1)
        #expect(alpha(4, 224) < 0.1)       // the side molding fades too
    }
}
