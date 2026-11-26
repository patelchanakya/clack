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

    @Test func bell() {
        #expect(ThemeSpec.spec(.typewriter).hasBell)
        #expect(!ThemeSpec.spec(.mechanical).hasBell)
    }

    @Test func brandName() { #expect(Brand.name == "Clack") }
}
