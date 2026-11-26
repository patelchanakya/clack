import Foundation

/// State the app and the keyboard share through the App Group: which keyboard the
/// person picked, whether Pro is unlocked, and how many keys they've struck.
///
/// The keyboard can only reach the App Group with Full Access, so it reads this with
/// `effectiveTheme(fullAccess:)` and falls back to the free Typewriter without it.
/// Strike counts are numbers per theme per day, never what was typed.
public final class ClackStore {
    public static let shared = ClackStore(defaults: SetupStatus.shared)

    private let defaults: UserDefaults?
    private static let keepDays = 35

    public init(defaults: UserDefaults?) {
        self.defaults = defaults
    }

    /// The keyboard the person picked on the Shelf. Kept when Pro lapses, so it comes
    /// back if they resubscribe.
    public var chosenTheme: ThemeID {
        get { defaults?.string(forKey: "chosenTheme").flatMap(ThemeID.init(rawValue:)) ?? .typewriter }
        set { defaults?.set(newValue.rawValue, forKey: "chosenTheme") }
    }

    /// Mirror of the Pro entitlement, written by the app.
    public var proUnlocked: Bool {
        get { defaults?.bool(forKey: "proUnlocked") ?? false }
        set { defaults?.set(newValue, forKey: "proUnlocked") }
    }

    /// The entitlement that unlocks every theme.
    public static let proEntitlement = "pro"

    /// Mirror the purchase layer's active entitlements for the keyboard (which can't
    /// ask the store itself). The chosen theme is kept, so a resubscribe restores it.
    public func apply(entitlements: Set<String>) {
        proUnlocked = entitlements.contains(Self.proEntitlement)
    }

    public func isOwned(_ id: ThemeID) -> Bool {
        ThemeSpec.spec(id).isFree || proUnlocked
    }

    /// What the keyboard should show right now.
    public func effectiveTheme(fullAccess: Bool) -> ThemeID {
        guard fullAccess, defaults != nil else { return .typewriter }
        let chosen = chosenTheme
        return isOwned(chosen) ? chosen : .typewriter
    }

    // MARK: strikes

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private func daysKey(_ id: ThemeID) -> String { "strikes.\(id.rawValue).days" }
    private func lifetimeKey(_ id: ThemeID) -> String { "strikes.\(id.rawValue).lifetime" }

    private func buckets(_ id: ThemeID) -> [String: Int] {
        defaults?.dictionary(forKey: daysKey(id)) as? [String: Int] ?? [:]
    }

    func add(strikes n: Int, to id: ThemeID, day: Date) {
        guard let defaults, n > 0 else { return }
        var b = buckets(id)
        let key = Self.dayFormat.string(from: day)
        b[key, default: 0] += n
        let cutoff = Self.dayFormat.string(from: day.addingTimeInterval(-Double(Self.keepDays) * 86400))
        b = b.filter { $0.key >= cutoff }          // yyyy-MM-dd sorts as text
        defaults.set(b, forKey: daysKey(id))
        defaults.set(defaults.integer(forKey: lifetimeKey(id)) + n, forKey: lifetimeKey(id))
    }

    public func strikes(_ id: ThemeID, on day: Date) -> Int {
        buckets(id)[Self.dayFormat.string(from: day)] ?? 0
    }

    public func strikes(_ id: ThemeID, since start: Date) -> Int {
        let from = Self.dayFormat.string(from: start)
        return buckets(id).filter { $0.key >= from }.values.reduce(0, +)
    }

    public func lifetimeStrikes(_ id: ThemeID) -> Int {
        defaults?.integer(forKey: lifetimeKey(id)) ?? 0
    }
}
