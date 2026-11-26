import AVFoundation
import Foundation
import Testing
@testable import ClackKit

struct SoundEngineTests {
    @Test func typewriterFilesExist() { expectFiles(.typewriter) }

    @Test(.disabled("Mechanical recordings land in Task 5"))
    func mechanicalFilesExist() { expectFiles(.mechanical) }

    @Test func modeCategory() {
        #expect(SoundEngine.category(for: .keyboard) == .ambient)
        #expect(SoundEngine.category(for: .app) == .playback)
    }

    private func expectFiles(_ id: ThemeID) {
        let files = SoundEngine.fileNames(for: id)
        #expect(!files.isEmpty)
        for (_, names) in files {
            #expect(!names.isEmpty)
            for n in names {
                #expect(Bundle.clackKit.url(forResource: n, withExtension: "wav") != nil, "missing \(n).wav")
            }
        }
    }
}
