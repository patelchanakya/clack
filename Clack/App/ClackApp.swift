import SwiftUI
import ClackKit
import UIKit

@main
struct ClackApp: App {
    @AppStorage("setupDone") private var setupDone = false

    init() {
        #if DEBUG
        // -clackDebugPro YES / -clackDebugTheme mechanical: test themes without a purchase
        let args = UserDefaults.standard
        if args.object(forKey: "clackDebugPro") != nil { ClackStore.shared.proUnlocked = args.bool(forKey: "clackDebugPro") }
        if let t = args.string(forKey: "clackDebugTheme").flatMap(ThemeID.init(rawValue:)) { ClackStore.shared.chosenTheme = t }
        // -clackMechDetail switches,motion (or all / none): strip Mechanical's detail back to compare
        if let d = args.string(forKey: MechanicalDetail.debugKey) { SetupStatus.shared?.set(d, forKey: MechanicalDetail.debugKey) }
        // -clackCRDetailOff window,bell: switch Cash Register details off ("" turns all back on)
        if let off = args.string(forKey: "clackCRDetailOff") { SetupStatus.shared?.set(off, forKey: CashRegisterDetail.offKey) }
        // -clackArcadeOff plexi,bolts (or "" for everything on): arcade detail flags
        if let off = args.string(forKey: "clackArcadeOff") { ArcadeDetail.setOff(off) }
        NSLog("CLACKDEBUG strikes typewriter lifetime=%d mechanical lifetime=%d",
              ClackStore.shared.lifetimeStrikes(.typewriter), ClackStore.shared.lifetimeStrikes(.mechanical))
        #endif
    }
    var body: some Scene {
        WindowGroup {
            if setupDone {
                ShelfHome()
            } else {
                OnboardingFlow { withAnimation { setupDone = true } }
            }
        }
    }
}

func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
