import AVFoundation
import UIKit

public enum SoundClass: Sendable { case key, space, delete, shift, ret, bell }

/// Low-latency, polyphonic sample player.
///
/// Performance contract: setup (file reads, engine start) happens off the main
/// thread so the keyboard appears instantly; the play path only schedules a
/// pre-decoded buffer on an already-running node, with a 5 ms output buffer.
public final class SoundEngine {
    /// `.keyboard` respects the ringer switch (system keyboards are silent on silent).
    /// `.app` plays on silent: in the app, pressing a key is the whole point.
    public enum Mode: Sendable { case keyboard, app }

    public let theme: ThemeID
    public let mode: Mode
    private let eq = AVAudioUnitEQ(numberOfBands: 1)

    public init(theme: ThemeID, mode: Mode) {
        self.theme = theme
        self.mode = mode
        let band = eq.bands[0]
        band.filterType = .lowPass
        band.frequency = 900
        band.bypass = true
    }

    /// Heard through cardboard: a sealed box's preview.
    public var muffled: Bool {
        get { !eq.bands[0].bypass }
        set { eq.bands[0].bypass = !newValue }
    }

    static func category(for mode: Mode) -> AVAudioSession.Category {
        mode == .keyboard ? .ambient : .playback
    }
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
    public var volume: Float = 0.9

    /// Sample files per class. Typewriter: real Hermes Precisa 305 recordings (see
    /// assets-src/typewriter/recordings). Mechanical: see assets-src/mechanical/recordings.
    public static func fileNames(for id: ThemeID) -> [SoundClass: [String]] {
        let p = ThemeSpec.spec(id).assetPrefix
        var f: [SoundClass: [String]] = [
            .key: (0..<10).map { "\(p)_key_\($0)" },
            .space: (0..<3).map { "\(p)_space_\($0)" },
            .delete: (0..<3).map { "\(p)_delete_\($0)" },
            .shift: (0..<3).map { "\(p)_shift_\($0)" },
            .ret: ["\(p)_return_0"],
        ]
        if id == .typewriter { f[.bell] = ["\(p)_bell_0"] }
        return f
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        let bundle = Bundle.clackKit
        var format: AVAudioFormat?
        for (cls, names) in Self.fileNames(for: theme) {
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
        // players → submix → low-pass (bypassed unless muffled) → main mixer.
        // The EQ has a single input, so the players meet in a mixer first.
        let submix = AVAudioMixerNode()
        engine.attach(submix)
        engine.attach(eq)
        engine.connect(submix, to: eq, format: format)
        engine.connect(eq, to: engine.mainMixerNode, format: format)
        for _ in 0..<12 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: submix, format: format)
            players.append(p)
        }
    }

    public func start() {
        guard !isRunning, !starting else { return }
        starting = true
        queue.async { [self] in
            loadIfNeeded()
            var ok = false
            if !players.isEmpty {
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(Self.category(for: mode), options: [.mixWithOthers])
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

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        queue.async { [self] in
            players.forEach { $0.stop() }
            engine.stop()
        }
    }

    public func play(_ cls: SoundClass) {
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
