import ClackKit
import Foundation

/// Pro: presenting the offer and mirroring the entitlement for the keyboard.
/// (Superwall is wired in the next step.)
final class Purchases {
    static let shared = Purchases()
    func presentPaywall(for theme: ThemeID) {}
    func restore() {}
}
