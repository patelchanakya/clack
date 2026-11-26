import UIKit

/// Setup state shared between the app and the keyboard extension.
enum SetupStatus {
    static let appGroup = "group.com.callingmoonshots.clack"
    static let keyboardBundleID = "com.callingmoonshots.clack.keyboard"
    private static let fullAccessKey = "fullAccessSeenAt"

    static var shared: UserDefaults? { UserDefaults(suiteName: appGroup) }

    /// Called by the extension. Writing to the shared container only succeeds
    /// when the user has granted Full Access, so a fresh timestamp is proof of it.
    static func recordKeyboardLaunch(hasFullAccess: Bool) {
        guard hasFullAccess else {
            shared?.removeObject(forKey: fullAccessKey)
            return
        }
        shared?.set(Date().timeIntervalSince1970, forKey: fullAccessKey)
    }

    static var fullAccessConfirmed: Bool {
        shared?.double(forKey: fullAccessKey) ?? 0 > 0
    }

    /// Whether the user has added Clack in Settings › Keyboards.
    static var keyboardAdded: Bool {
        if let list = UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String],
           list.contains(where: { $0.hasPrefix(keyboardBundleID) }) {
            return true
        }
        return UITextInputMode.activeInputModes.contains { isClack($0) }
    }

    static func isClack(_ mode: UITextInputMode?) -> Bool {
        guard let mode else { return false }
        let sel = NSSelectorFromString("identifier")
        guard mode.responds(to: sel), let id = mode.perform(sel)?.takeUnretainedValue() as? String else { return false }
        return id.hasPrefix(keyboardBundleID)
    }
}
