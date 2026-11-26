import CoreGraphics
import Testing
@testable import ClackKit

struct LayoutTests {
    @Test func squareFace() {
        let sq = KeyboardView.faceSize(widthUnits: 1, cell: 38, style: .square)
        #expect(abs(sq.width - 34.96) < 0.001)
        #expect(abs(sq.height - 32.68) < 0.001)
        let rd = KeyboardView.faceSize(widthUnits: 1, cell: 38, style: .round)
        #expect(abs(rd.width - 32.68) < 0.001)
        #expect(abs(rd.height - 32.68) < 0.001)
    }

    @Test func wideKeysKeepTheGap() {
        // a 2.5-unit return leaves the same gap to its neighbours as a letter
        let sq = KeyboardView.faceSize(widthUnits: 2.5, cell: 38, style: .square)
        #expect(abs(sq.width - (2.5 * 38 - 38 * 0.08)) < 0.001)
        let rd = KeyboardView.faceSize(widthUnits: 2.5, cell: 38, style: .round)
        #expect(abs(rd.width - (2.5 * 38 - 38 * 0.14)) < 0.001)
    }
}

extension LayoutTests {
    /// Without typebars the rows spread over the panel instead of sitting low under empty space.
    @Test func plateRowsUseTheHeight() {
        let tb = KeyboardView.rowMetrics(width: 402, typebars: true)
        let pl = KeyboardView.rowMetrics(width: 402, typebars: false)
        #expect(pl.firstRowY < tb.firstRowY - 15)
        #expect(pl.pitch > tb.pitch)
        // bottom row lands in the same place either way
        #expect(abs((pl.firstRowY + 3 * pl.pitch) - (tb.firstRowY + 3 * tb.pitch)) < 0.001)
        // and the top row still clears the panel's top edge
        #expect(pl.firstRowY - 402.0 / 10 * 0.86 / 2 > 20)
    }
}
