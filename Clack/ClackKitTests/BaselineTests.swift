import Foundation
import Testing
@testable import ClackKit

struct BaselineTests {
    @Test func resourcesLoad() {
        #expect(Bundle.clackKit.url(forResource: "tw_key_0", withExtension: "wav") != nil)
        #expect(Bundle.clackKit.url(forResource: "key_round_black_up", withExtension: "png") != nil)
    }
}
