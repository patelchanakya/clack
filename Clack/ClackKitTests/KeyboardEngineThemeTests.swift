import Testing
import UIKit
@testable import ClackKit

@MainActor
struct KeyboardEngineThemeTests {
    private func engine(_ theme: ThemeID) -> KeyboardEngine {
        KeyboardEngine(target: TextTarget(insert: { _ in }, deleteBackward: {}, contextBefore: { "" },
                                          autocapitalization: { .sentences }, returnKeyType: { .default }),
                       theme: theme)
    }

    /// Keys, sounds and strike counts must all belong to the theme actually drawn,
    /// even when a chosen theme's images aren't available.
    @Test func themeMatchesRenderer() {
        for id in ThemeID.allCases {
            let e = engine(id)
            #expect(e.theme == KeyRenderer.shared(id).theme)
            #expect(e.sound.theme == e.theme)
            let e2 = engine(.typewriter)
            e2.setTheme(id)
            #expect(e2.theme == KeyRenderer.shared(id).theme)
            #expect(e2.sound.theme == e2.theme)
        }
    }
}
