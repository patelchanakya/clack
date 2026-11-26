import Foundation
import Testing
@testable import ClackKit

struct StrikeCounterTests {
    private let noon = Date(timeIntervalSince1970: 1_795_000_000)

    @Test func counter_batches() {
        let s = ClackStore(defaults: freshDefaults())
        let c = StrikeCounter(store: s, theme: .typewriter, batch: 50, now: { noon })
        for _ in 0..<49 { c.strike() }
        #expect(s.lifetimeStrikes(.typewriter) == 0)
        c.strike()
        #expect(s.lifetimeStrikes(.typewriter) == 50)
        for _ in 0..<3 { c.strike() }
        c.flush()
        #expect(s.lifetimeStrikes(.typewriter) == 53)
    }

    @Test func counter_noDoubleFlush() {
        let s = ClackStore(defaults: freshDefaults())
        let c = StrikeCounter(store: s, theme: .typewriter, batch: 50, now: { noon })
        for _ in 0..<7 { c.strike() }
        c.flush()
        c.flush()
        #expect(s.lifetimeStrikes(.typewriter) == 7)
    }

    @Test func counter_dayRollover() {
        let s = ClackStore(defaults: freshDefaults())
        var now = Calendar.current.startOfDay(for: noon).addingTimeInterval(-60)   // 23:59
        let c = StrikeCounter(store: s, theme: .typewriter, batch: 50, now: { now })
        for _ in 0..<4 { c.strike() }
        now = now.addingTimeInterval(120)                                          // 00:01
        for _ in 0..<6 { c.strike() }
        c.flush()
        let yesterday = Calendar.current.startOfDay(for: now).addingTimeInterval(-1)
        #expect(s.strikes(.typewriter, on: yesterday) == 4)
        #expect(s.strikes(.typewriter, on: now) == 6)
        #expect(s.strikes(.typewriter, since: now.addingTimeInterval(-7 * 86400)) == 10)
        #expect(s.lifetimeStrikes(.typewriter) == 10)
    }

    @Test func oldBucketsDropped() {
        let s = ClackStore(defaults: freshDefaults())
        s.add(strikes: 9, to: .typewriter, day: noon.addingTimeInterval(-40 * 86400))
        s.add(strikes: 1, to: .typewriter, day: noon)
        #expect(s.strikes(.typewriter, since: noon.addingTimeInterval(-60 * 86400)) == 1)
        #expect(s.lifetimeStrikes(.typewriter) == 10)
    }
}
