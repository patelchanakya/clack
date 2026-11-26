import AVFoundation
import UIKit

enum SoundClass { case key, space, delete, shift, ret, bell }

/// Low-latency, polyphonic sample player.
///
/// Performance contract: setup (file reads, engine start) happens off the main
/// thread so the keyboard appears instantly; the play path only schedules a
/// pre-decoded buffer on an already-running node, with a 5 ms output buffer.
final class SoundEngine {
    private let queue = DispatchQueue(label: "clack.sound", qos: .userInteractive)
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var next = 0
    private var buffers: [SoundClass: [AVAudioPCMBuffer]] = [:]
    private var lastVariant: [SoundClass: Int] = [:]
    private var loaded = false
    /// Read on the main thread; written on the main thread once the engine is up.
    private(set) var isRunning = false
    private var starting = false
    var volume: Float = 0.9

    private static let files: [SoundClass: [String]] = [
        // real Hermes Precisa 305 recordings (BigSoundBank, CC0); see assets-src/typewriter/recordings
        .key: (0..<10).map { "tw_key_\($0)" },
        .space: (0..<3).map { "tw_space_\($0)" },
        .delete: (0..<3).map { "tw_delete_\($0)" },
        .shift: (0..<3).map { "tw_shift_\($0)" },
        .ret: ["tw_return_0"],
        .bell: ["tw_bell_0"],
    ]

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        let bundle = Bundle(for: SoundEngine.self)
        var format: AVAudioFormat?
        for (cls, names) in Self.files {
            buffers[cls] = names.compactMap { name in
                guard let url = bundle.url(forResource: name, withExtension: "wav"),
                      let file = try? AVAudioFile(forReading: url),
                      let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
                else { return nil }
                try? file.read(into: buf)
                format = file.processingFormat
                return buf
            }
        }
        guard let format else { return }
        for _ in 0..<12 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
    }

    func start() {
        guard !isRunning, !starting else { return }
        starting = true
        queue.async { [self] in
            loadIfNeeded()
            var ok = false
            if !players.isEmpty {
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.ambient, options: [.mixWithOthers])
                    try session.setPreferredIOBufferDuration(0.005)
                    try session.setActive(true)
                    engine.prepare()
                    try engine.start()
                    players.forEach { $0.play() }
                    ok = true
                } catch {
                    ok = false
                }
            }
            #if CLACK_PERF
            let counts = buffers.map { "\($0.key)=\($0.value.count)" }.sorted().joined(separator: " ")
            NSLog("CLACKPERF sound engine ok=%d players=%d %@", ok ? 1 : 0, players.count, counts)
            #endif
            DispatchQueue.main.async {
                self.isRunning = ok
                self.starting = false
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        queue.async { [self] in
            players.forEach { $0.stop() }
            engine.stop()
        }
    }

    func play(_ cls: SoundClass) {
        guard isRunning else { start(); return }
        guard let set = buffers[cls], !set.isEmpty else { return }
        var i = Int.random(in: 0..<set.count)
        if set.count > 1, i == lastVariant[cls] { i = (i + 1) % set.count }
        lastVariant[cls] = i
        let p = players[next]
        next = (next + 1) % players.count
        p.volume = volume * Float.random(in: 0.88...1.0)
        p.scheduleBuffer(set[i], at: nil, options: .interrupts)
        if !p.isPlaying { p.play() }
        #if CLACK_PERF
        NSLog("CLACKPERF sound %@ variant=%d playing=%d", "\(cls)", i, p.isPlaying ? 1 : 0)
        #endif
    }
}
