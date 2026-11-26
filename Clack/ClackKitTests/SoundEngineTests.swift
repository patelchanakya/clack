import AVFoundation
import Foundation
import Testing
@testable import ClackKit

struct SoundEngineTests {
    @Test func typewriterFilesExist() { expectFiles(.typewriter) }

    @Test func mechanicalFilesExist() { expectFiles(.mechanical) }

    @Test func cashRegisterFilesExist() { expectFiles(.cashRegister) }
    @Test func arcadeFilesExist() { expectFiles(.arcade) }

    @Test func modeCategory() {
        #expect(SoundEngine.category(for: .keyboard) == .ambient)
        #expect(SoundEngine.category(for: .app) == .playback)
    }

    /// Starts the real audio graph and plays every class, muffled and not.
    @Test(arguments: [SoundEngine.Mode.keyboard, .app])
    func startsAndPlays(mode: SoundEngine.Mode) async throws {
        let e = SoundEngine(theme: .typewriter, mode: mode)
        e.start()
        for _ in 0..<100 where !(await MainActor.run { e.isRunning }) { try await Task.sleep(for: .milliseconds(20)) }
        await MainActor.run {
            #expect(e.isRunning)
            e.play(.key); e.play(.space); e.play(.bell)
            e.muffled = true
            e.play(.key)
            #expect(e.muffled)
            e.stop()
        }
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
