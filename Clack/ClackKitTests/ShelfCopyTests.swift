import Testing
@testable import ClackKit

struct ShelfCopyTests {
    @Test func notAdded() {
        #expect(ShelfCopy.detailStatus(theme: .typewriter, chosen: .typewriter, owned: true, fullAccess: true, keyboardAdded: false)
                == "\(Brand.name) isn't turned on in Settings yet.")
    }

    @Test func needsFullAccess() {
        // Review Focus 1: Pro, Mechanical chosen, Full Access off
        #expect(ShelfCopy.detailStatus(theme: .mechanical, chosen: .mechanical, owned: true, fullAccess: false, keyboardAdded: true)
                == "Other keyboards need Full Access. Until then you'll see the Typewriter.")
    }

    @Test func inEffect() {
        #expect(ShelfCopy.detailStatus(theme: .mechanical, chosen: .mechanical, owned: true, fullAccess: true, keyboardAdded: true)
                == "In your keyboard")
        #expect(ShelfCopy.detailStatus(theme: .typewriter, chosen: .typewriter, owned: true, fullAccess: false, keyboardAdded: true)
                == "In your keyboard")
    }

    @Test func ownedNotChosen() {
        #expect(ShelfCopy.detailStatus(theme: .typewriter, chosen: .mechanical, owned: true, fullAccess: true, keyboardAdded: true) == nil)
    }

    @Test func weeklyLine() {
        #expect(ShelfCopy.weeklyLine(strikes: 12408, theme: .typewriter) == "12,408 strikes on No. 01 this week")
        #expect(ShelfCopy.weeklyLine(strikes: 1, theme: .mechanical) == "1 strike on No. 02 this week")
        #expect(ShelfCopy.weeklyLine(strikes: 0, theme: .typewriter) == "Every key you strike on No. 01 counts here")
    }
}
