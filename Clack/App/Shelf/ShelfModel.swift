import ClackKit
import Foundation
import Observation

/// What the Shelf shows, read from the shared store and setup state. Refreshed whenever the
/// app comes to the front (the person may have changed Settings or typed in other apps).
@Observable
final class ShelfModel {
    private let store: ClackStore
    private(set) var chosen: ThemeID
    private(set) var pro: Bool
    private(set) var fullAccess = SetupStatus.fullAccessConfirmed
    private(set) var keyboardAdded = SetupStatus.keyboardAdded
    private(set) var tick = 0

    init(store: ClackStore = .shared) {
        self.store = store
        chosen = store.chosenTheme
        pro = store.proUnlocked
    }

    func refresh() {
        chosen = store.chosenTheme
        pro = store.proUnlocked
        fullAccess = SetupStatus.fullAccessConfirmed
        keyboardAdded = SetupStatus.keyboardAdded
        tick += 1
    }

    func isOwned(_ id: ThemeID) -> Bool { store.isOwned(id) }

    /// The keyboard in the light: the chosen one if owned, else the free Typewriter.
    var lit: ThemeID { isOwned(chosen) ? chosen : .typewriter }

    /// Owned keyboards that aren't in the light, each on its own shelf.
    var ownedOthers: [ThemeID] { ThemeID.allCases.filter { isOwned($0) && $0 != lit } }

    var sealed: [ThemeID] { ThemeID.allCases.filter { !isOwned($0) } }

    func choose(_ id: ThemeID) {
        guard isOwned(id) else { return }
        store.chosenTheme = id
        refresh()
    }

    func weeklyStrikes(_ id: ThemeID) -> Int {
        _ = tick
        return store.strikes(id, since: Calendar.current.date(byAdding: .day, value: -6, to: Date()) ?? Date())
    }

    func lifetimeStrikes(_ id: ThemeID) -> Int {
        _ = tick
        return store.lifetimeStrikes(id)
    }

    func status(_ id: ThemeID) -> String? {
        ShelfCopy.detailStatus(theme: id, chosen: chosen, owned: isOwned(id), fullAccess: fullAccess, keyboardAdded: keyboardAdded)
    }

    /// Mirror a fresh entitlement read (Task 10's purchase layer calls this).
    func setPro(_ on: Bool) {
        store.proUnlocked = on
        refresh()
    }
}
