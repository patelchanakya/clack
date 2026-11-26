import Foundation

/// Counts key strikes in memory and writes them to the shared store in batches, so
/// the press path never touches disk. Losing the process loses at most one batch.
public final class StrikeCounter {
    private let store: ClackStore
    private let theme: ThemeID
    private let batch: Int
    private let now: () -> Date
    private var pending = 0
    private var pendingDay: Date?

    public init(store: ClackStore, theme: ThemeID, batch: Int = 50, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.theme = theme
        self.batch = batch
        self.now = now
    }

    public func strike() {
        let t = now()
        if let d = pendingDay, !Calendar.current.isDate(d, inSameDayAs: t) { flush() }
        if pendingDay == nil { pendingDay = t }
        pending += 1
        if pending >= batch { flush() }
    }

    public func flush() {
        guard pending > 0, let day = pendingDay else { return }
        store.add(strikes: pending, to: theme, day: day)
        pending = 0
        pendingDay = nil
    }
}
