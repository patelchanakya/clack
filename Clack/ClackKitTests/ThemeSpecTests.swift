import Testing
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

    @Test func arcadeValues() {
        let s = ThemeSpec.spec(.arcade)
        #expect(s.number == 4)
        #expect(s.name == "Arcade")
        #expect(!s.isFree)
        #expect(s.assetPrefix == "ar")
        #expect(s.mechanism == .panel)
        #expect(!s.hasBell)
    }

    @Test func catalogueNumbersUnique() {
        let n = ThemeSpec.all.map(\.number)
        #expect(Set(n).count == n.count)
    }

    @Test func bell() {
        #expect(ThemeSpec.spec(.typewriter).hasBell)
        #expect(!ThemeSpec.spec(.mechanical).hasBell)
    }

    @Test func brandName() { #expect(Brand.name == "Clack") }
}
