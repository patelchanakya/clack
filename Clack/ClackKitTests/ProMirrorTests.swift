import Testing
@testable import ClackKit

struct ProMirrorTests {
    @Test func proEntitlementUnlocks() {
        let s = ClackStore(defaults: freshDefaults())
        s.apply(entitlements: ["pro"])
        #expect(s.proUnlocked)
        #expect(s.isOwned(.mechanical))
    }

    @Test func noEntitlementLocks() {
        let s = ClackStore(defaults: freshDefaults())
        s.proUnlocked = true
        s.chosenTheme = .mechanical
        s.apply(entitlements: [])
        #expect(!s.proUnlocked)
        #expect(s.chosenTheme == .mechanical)                 // kept for a resubscribe
        #expect(s.effectiveTheme(fullAccess: true) == .typewriter)
    }

    @Test func otherEntitlementsIgnored() {
        let s = ClackStore(defaults: freshDefaults())
        s.apply(entitlements: ["something_else"])
        #expect(!s.proUnlocked)
    }
}
