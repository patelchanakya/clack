import Testing
import UIKit
@testable import ClackKit

struct ThemeSpecTests {
    @Test func typewriterValues() {
        let s = ThemeSpec.spec(.typewriter)
        #expect(s.number == 1)
        #expect(s.name == "Typewriter")
        #expect(s.isFree)
        #expect(s.assetPrefix == "tw")
        #expect(s.mechanism == .typebars)
        #expect(s.placard.contains { $0.label == "Bell" && $0.value == "Rings at column 60" })
    }

    @Test func mechanicalValues() {
        let s = ThemeSpec.spec(.mechanical)
        #expect(s.number == 2)
        #expect(s.name == "Mechanical")
        #expect(!s.isFree)
        #expect(s.assetPrefix == "mk")
        #expect(s.mechanism == .plate)
    }

    @Test func cashRegisterValues() {
        let s = ThemeSpec.spec(.cashRegister)
        #expect(s.number == 3)
        #expect(s.name == "Cash Register")
        #expect(!s.isFree)
        #expect(s.assetPrefix == "cr")
        #expect(s.mechanism == .register)
        #expect(s.keyShape == .round)
        #expect(s.hasTopMechanism)
        #expect(!s.hasBell)    // the register's bell is on return, not a margin bell
        #expect(UIFont(name: s.legendFontName, size: 12) != nil)
    }

    @Test func arcadeValues() {
        let s = ThemeSpec.spec(.arcade)
        #expect(s.number == 4)
        #expect(s.name == "Arcade")
        #expect(!s.isFree)
        #expect(s.assetPrefix == "ar")
        #expect(s.mechanism == .panel)
        #expect(!s.hasTopMechanism)
        #expect(!s.hasBell)
    }

    @Test func catalogueNumbersUnique() {
        let n = ThemeSpec.all.map(\.number)
        #expect(Set(n).count == n.count)
    }

    /// Every image the register theme needs is bundled, so it never falls back to the Typewriter.
    @Test func cashRegisterRendererLoads() {
        #expect(KeyRenderer.shared(.cashRegister).theme == .cashRegister)
    }

    @Test func registerDetailFlags() {
        #expect(CashRegisterDetail.parse(off: nil) == .all)
        #expect(CashRegisterDetail.parse(off: "") == .all)
        let d = CashRegisterDetail.parse(off: "window, bell,unknown")
        #expect(!d.contains(.window) && !d.contains(.bell))
        #expect(d.contains(.crank) && d.contains(.stems))
    }

    @Test func bell() {
        #expect(ThemeSpec.spec(.typewriter).hasBell)
        #expect(!ThemeSpec.spec(.mechanical).hasBell)
    }

    @Test func brandName() { #expect(Brand.name == "Clack") }
}
