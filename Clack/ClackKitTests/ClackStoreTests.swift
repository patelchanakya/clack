import Foundation
import Testing
@testable import ClackKit

func freshDefaults() -> UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }

struct ClackStoreTests {
    @Test func effectiveTheme_noFullAccess_isTypewriter() {
        let s = ClackStore(defaults: freshDefaults())
        s.chosenTheme = .mechanical
        s.proUnlocked = true
        #expect(s.effectiveTheme(fullAccess: false) == .typewriter)
    }

    @Test func effectiveTheme_lapsed_isTypewriter() {
        let s = ClackStore(defaults: freshDefaults())
        s.chosenTheme = .mechanical
        s.proUnlocked = false
        #expect(s.effectiveTheme(fullAccess: true) == .typewriter)
        #expect(s.chosenTheme == .mechanical)
    }

    @Test func effectiveTheme_pro_isChosen() {
        let s = ClackStore(defaults: freshDefaults())
        s.chosenTheme = .mechanical
        s.proUnlocked = true
        #expect(s.effectiveTheme(fullAccess: true) == .mechanical)
    }

    @Test func ownership() {
        let s = ClackStore(defaults: freshDefaults())
        #expect(s.isOwned(.typewriter))
        #expect(!s.isOwned(.mechanical))
        s.proUnlocked = true
        #expect(s.isOwned(.mechanical))
    }

    @Test func sharedBetweenInstances() {
        let d = freshDefaults()
        ClackStore(defaults: d).chosenTheme = .mechanical
        #expect(ClackStore(defaults: d).chosenTheme == .mechanical)
    }

    @Test func nilDefaults_noCrash() {
        let s = ClackStore(defaults: nil)
        s.chosenTheme = .mechanical
        s.proUnlocked = true
        s.add(strikes: 5, to: .typewriter, day: Date())
        #expect(s.effectiveTheme(fullAccess: true) == .typewriter)
        #expect(s.lifetimeStrikes(.typewriter) == 0)
    }
}
