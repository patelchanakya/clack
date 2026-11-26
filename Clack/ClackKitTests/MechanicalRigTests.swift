import Foundation
import Testing
import UIKit
@testable import ClackKit

@MainActor
struct MechanicalRigTests {
    @Test func flagsParse() {
        #expect(MechanicalDetail.parse("all") == .all)
        #expect(MechanicalDetail.parse("none") == [])
        #expect(MechanicalDetail.parse("switches, motion") == [.switches, .motion])
        #expect(MechanicalDetail.parse("dust,bogus") == [.dust])
    }

    /// The slider tab is only ever seen through its slot: at rest its top shows just
    /// below the cap, pressed it is still inside the slot.
    @Test func tabStaysInItsSlot() {
        let tabTopRest = MechGeo.v(-0.71, -0.53)
        let tabBottomPressed = MechGeo.v(-0.71, -0.53 - 0.17) - MechGeo.travelV
        #expect(tabTopRest < MechGeo.slotTopV + 0.05)
        #expect(tabBottomPressed > MechGeo.slotBottomV)
        // and the cap's front edge never reaches down over the tab's resting top
        let capFrontBottom = MechGeo.v(-1.0, 0)
        #expect(capFrontBottom > tabTopRest)
    }

    @Test func everyPartIsBundled() {
        let r = KeyRenderer.shared(.mechanical)
        #expect(r.theme == .mechanical)
        for n in ["mk_housing", "mk_tab", "mk_leaf", "mk_stab", "mk_stabtab", "mk_capshadow_up", "mk_capshadow_down", "mk_capshadow_float_up", "mk_capshadow_float_down",
                  "mk_rail", "mk_badge", "mk_leds", "mk_ledon", "mk_screw"] {
            #expect(MechanicalParts.shared.image(n, unit: 17, scale: 3, renderer: r) != nil, "\(n)")
        }
    }

    private func engine() -> KeyboardEngine {
        let e = KeyboardEngine(target: TextTarget(insert: { _ in }, deleteBackward: {}, contextBefore: { "" },
                                                  autocapitalization: { .none }, returnKeyType: { .default }),
                               theme: .mechanical)
        e.view.frame = CGRect(x: 0, y: 0, width: 402, height: KeyboardView.height(forWidth: 402))
        e.view.layoutIfNeeded()
        return e
    }

    @Test func keysGetRigsOnlyForMechanical() {
        let e = engine()
        let keys = e.view.subviews.compactMap { $0 as? KeyView }
        #expect(!keys.isEmpty)
        let allRigged = keys.allSatisfy { $0.hasRig }
        #expect(allRigged)
        e.setTheme(.typewriter)
        e.view.layoutIfNeeded()
        let noneRigged = e.view.subviews.compactMap { $0 as? KeyView }.allSatisfy { !$0.hasRig }
        #expect(noneRigged)
    }

    @Test func capsLockLightsTheLED() {
        let e = engine()
        let shift = KeySpec(kind: .shift, width: 1.5)
        #expect(!e.view.capsLockLit)
        e.keyDown(shift)
        e.keyDown(shift)    // double tap: caps lock
        #expect(e.view.capsLockLit)
        Thread.sleep(forTimeInterval: 0.35)   // a separate tap, not a double tap
        e.keyDown(shift)
        #expect(!e.view.capsLockLit)
    }

    /// A pressed key's cap rides down the switch; release brings it home.
    @Test func pressMovesTheCap() {
        let e = engine()
        guard let k = e.view.subviews.compactMap({ $0 as? KeyView }).first(where: { !$0.isHidden }) else {
            Issue.record("no key"); return
        }
        let capMover = k.subviews[0]    // everything that rides the stem (the switch is a layer below it)
        #expect(capMover.transform.ty == 0)
        k.setPressed(true, touchX: k.bounds.midX)
        #expect(capMover.layer.transform.m42 > 1)
        k.setPressed(false)
        #expect(capMover.layer.transform.m42 == 0)
        snapshot(e.view, "mechanical_rest")
    }

    /// Writes a picture of the keyboard when CLACK_SNAPSHOT_DIR is set (for design docs).
    private func snapshot(_ v: UIView, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["CLACK_SNAPSHOT_DIR"] else { return }
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 3
        let img = UIGraphicsImageRenderer(bounds: v.bounds, format: fmt).image { ctx in
            UIColor(red: 0.82, green: 0.83, blue: 0.86, alpha: 1).setFill()
            ctx.fill(v.bounds)
            v.layer.render(in: ctx.cgContext)
        }
        try? img.pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    @Test func capsLockSnapshot() {
        let e = engine()
        let shift = KeySpec(kind: .shift, width: 1.5)
        e.keyDown(shift)
        e.keyDown(shift)
        snapshot(e.view, "mechanical_capslock")
    }
}
