import Foundation

/// Words the Shelf shows about a keyboard's state. Pure, so it's tested.
public enum ShelfCopy {
    /// The status line on a keyboard's detail view; nil when it just offers "Use this one".
    public static func detailStatus(theme: ThemeID, chosen: ThemeID, owned: Bool, fullAccess: Bool, keyboardAdded: Bool) -> String? {
        if !keyboardAdded { return "\(Brand.name) isn't turned on in Settings yet." }
        guard owned, theme == chosen else { return nil }
        if !ThemeSpec.spec(theme).isFree && !fullAccess {
            return "Other keyboards need Full Access. Until then you'll see the Typewriter."
        }
        return "In your keyboard"
    }

    public static func weeklyLine(strikes: Int, theme: ThemeID) -> String {
        let no = ThemeSpec.spec(theme).catalogueNumber
        guard strikes > 0 else { return "Every key you strike on \(no) counts here" }
        let n = strikes.formatted(.number.locale(Locale(identifier: "en_US")))
        return "\(n) \(strikes == 1 ? "strike" : "strikes") on \(no) this week"
    }
}
