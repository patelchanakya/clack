import UIKit

/// Where text goes: the host app's text field (extension) or a demo text view (app).
public struct TextTarget {
    public var insert: (String) -> Void
    public var deleteBackward: () -> Void
    public var contextBefore: () -> String?
    public var autocapitalization: () -> UITextAutocapitalizationType
    public var returnKeyType: () -> UIReturnKeyType

    public init(insert: @escaping (String) -> Void, deleteBackward: @escaping () -> Void,
                contextBefore: @escaping () -> String?,
                autocapitalization: @escaping () -> UITextAutocapitalizationType,
                returnKeyType: @escaping () -> UIReturnKeyType) {
        self.insert = insert
        self.deleteBackward = deleteBackward
        self.contextBefore = contextBefore
        self.autocapitalization = autocapitalization
        self.returnKeyType = returnKeyType
    }
}

/// Typing behaviour: shift / caps lock, pages, auto-capitalisation, double-space
/// period, delete repeat, sound, haptics and typebar strikes.
public final class KeyboardEngine: KeyboardViewDelegate {
    enum Shift { case off, once, locked }

    public let view: KeyboardView
    private(set) var sound: SoundEngine
    public private(set) var theme: ThemeID
    var target: TextTarget
    public var onGlobe: (() -> Void)?
    public var showGlobe = false { didSet { reload() } }
    /// Custom audio needs Full Access in the keyboard extension; without it use the system click.
    public var useCustomSound = true
    public var useHaptics = true

    private var page: KeyboardPage = .letters
    private var shift: Shift = .off
    private var shiftWasAuto = false
    private var lastShiftTap: TimeInterval = 0
    private var lastSpace: TimeInterval = 0
    private var deleteTimer: Timer?
    /// Typewriter margin bell: rings once as a line passes this column, like the
    /// real warning a few characters before the right margin. Re-arms on return.
    private let bellColumn = 60
    private var column = 0 { didSet { if column != oldValue { view.setCarriage(column: column) } } }
    private var bellArmed = true
    private var deleteCount = 0
    // A typewriter key is a hard, short strike: rigid for letters, weightier for
    // the big mechanical keys, heaviest for the carriage return.
    private let haptic = UIImpactFeedbackGenerator(style: .rigid)
    private let midHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let heavyHaptic = UIImpactFeedbackGenerator(style: .heavy)

    public init(target: TextTarget, theme: ThemeID = .typewriter) {
        // decode the theme's images off the main thread while the view is built
        DispatchQueue.global(qos: .userInteractive).async { _ = KeyRenderer.shared(theme) }
        self.target = target
        // a theme whose images aren't available falls back; everything follows what's drawn
        let renderer = KeyRenderer.shared(theme)
        self.theme = renderer.theme
        sound = SoundEngine(theme: renderer.theme, mode: .keyboard)
        view = KeyboardView()
        view.setRenderer(renderer)
        view.delegate = self
        reload()
        updateAutoShift()
    }

    // MARK: public

    public func textDidChange() {
        syncColumn()
        updateAutoShift()
        view.refreshLegends()
    }

    /// Called once per key-down, for the strike counter.
    public var onStrike: (() -> Void)?

    /// Switch to another theme's keys and sounds. Called when the keyboard appears,
    /// never on the press path.
    public func setTheme(_ id: ThemeID) {
        let renderer = KeyRenderer.shared(id)
        guard renderer.theme != theme else { return }
        theme = renderer.theme
        let wasRunning = sound.isRunning
        sound.stop()
        sound = SoundEngine(theme: theme, mode: .keyboard)
        if wasRunning { sound.start() }
        view.setRenderer(renderer)
    }

    public func start() {
        if useCustomSound { sound.start() }
        haptic.prepare(); midHaptic.prepare(); heavyHaptic.prepare()
    }

    public func stop() {
        stopDelete()
        sound.stop()
    }

    // MARK: legends

    private func reload() {
        view.configure(page: page, showGlobe: showGlobe) { [weak self] spec in
            self?.legend(for: spec) ?? (nil, nil)
        }
    }

    private func legend(for spec: KeySpec) -> (String?, String?) {
        switch spec.kind {
        case .char(let s):
            return (page == .letters && shift != .off ? s.uppercased() : s, nil)
        case .shift:
            switch shift {
            case .off: return (nil, "shift")
            case .once: return (nil, "shift.fill")
            case .locked: return (nil, "capslock.fill")
            }
        case .delete: return (nil, "delete.left")
        case .space: return (nil, nil)
        case .globe: return (nil, "globe")
        case .page(let p):
            switch p {
            case .letters: return ("ABC", nil)
            case .numbers: return ("123", nil)
            case .symbols: return ("#+=", nil)
            }
        case .ret:
            switch target.returnKeyType() {
            case .go: return ("go", nil)
            case .search, .google, .yahoo: return ("search", nil)
            case .send: return ("send", nil)
            case .done: return ("done", nil)
            case .next: return ("next", nil)
            case .join: return ("join", nil)
            case .route: return ("route", nil)
            case .continue: return ("continue", nil)
            default: return (nil, "return")
            }
        }
    }

    // MARK: KeyboardViewDelegate

    func keyDown(_ key: KeySpec) {
        feedback(for: key)
        onStrike?()
        switch key.kind {
        case .delete:
            performDelete()
            deleteCount = 0
            deleteTimer?.invalidate()
            deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.42, repeats: false) { [weak self] _ in
                self?.startDeleteRepeat()
            }
        case .shift:
            let now = CACurrentMediaTime()
            if now - lastShiftTap < 0.3 {
                shift = .locked
            } else {
                shift = shift == .off ? .once : .off
            }
            shiftWasAuto = false
            lastShiftTap = now
            view.refreshLegends()
        default:
            break
        }
    }

    func keyCommit(_ key: KeySpec) {
        switch key.kind {
        case .char(let s):
            let out = page == .letters && shift != .off ? s.uppercased() : s
            target.insert(out)
            advanceColumn()
            if shift == .once { shift = .off }
            if page != .letters, s == "'" { switchPage(.letters) }
            updateAutoShift()
            view.refreshLegends()
        case .space:
            let now = CACurrentMediaTime()
            let before = target.contextBefore() ?? ""
            if now - lastSpace < 0.5, before.hasSuffix(" "),
               let prev = before.dropLast().last, prev.isLetter || prev.isNumber {
                target.deleteBackward()
                target.insert(". ")
                lastSpace = 0
            } else {
                target.insert(" ")
                lastSpace = now
            }
            advanceColumn()
            if page != .letters { switchPage(.letters) }
            updateAutoShift()
            view.refreshLegends()
        case .ret:
            target.insert("\n")
            column = 0
            bellArmed = true
            lastOwnEdit = CACurrentMediaTime()
            updateAutoShift()
            view.refreshLegends()
        case .page(let p):
            switchPage(p)
        case .globe:
            onGlobe?()
        case .delete, .shift:
            break
        }
    }

    func keyUp(_ key: KeySpec) {
        if key.kind == .delete { stopDelete() }
    }

    // MARK: helpers

    private func feedback(for key: KeySpec) {
        let cls: SoundClass
        switch key.kind {
        case .char: cls = .key
        case .space: cls = .space
        case .delete: cls = .delete
        case .shift, .page, .globe: cls = .shift
        case .ret: cls = .ret
        }
        if useCustomSound {
            sound.play(cls)
        } else {
            UIDevice.current.playInputClick()
        }
        if useHaptics {
            let g: UIImpactFeedbackGenerator
            let i: CGFloat
            switch key.kind {
            case .ret: g = heavyHaptic; i = 1.0
            case .space, .delete, .shift, .page: g = midHaptic; i = 0.7
            default: g = haptic; i = 0.85
            }
            g.impactOccurred(intensity: i)
            g.prepare()
        }
    }

    private func advanceColumn() {
        lastOwnEdit = CACurrentMediaTime()
        column += 1
        if bellArmed, column >= bellColumn, ThemeSpec.spec(theme).hasBell {
            bellArmed = false
            #if CLACK_PERF
            NSLog("CLACKPERF bell at column %d", column)
            #endif
            if useCustomSound { sound.play(.bell) }
            view.ringBell()
        }
    }

    /// Re-read the column only when something other than our own keystroke changed
    /// the text (cursor moved, message sent and field cleared). The host's context is
    /// often truncated, so it can't be trusted to measure a long line.
    private var lastOwnEdit: CFTimeInterval = 0
    private func syncColumn() {
        guard CACurrentMediaTime() - lastOwnEdit > 0.35, let c = target.contextBefore() else { return }
        if let nl = c.lastIndex(of: "\n") {
            column = c.distance(from: c.index(after: nl), to: c.endIndex)
        } else if c.isEmpty {
            column = 0
        }
        if column < bellColumn - 4 { bellArmed = true }
    }

    private func switchPage(_ p: KeyboardPage) {
        guard p != page else { return }
        page = p
        if p != .letters, shift == .once { shift = .off }
        reload()
    }

    private func updateAutoShift() {
        guard shift != .locked else { return }
        let wantsCap: Bool = {
            guard page == .letters else { return false }
            switch target.autocapitalization() {
            case .none: return false
            case .allCharacters: return true
            case .words:
                guard let c = target.contextBefore(), let last = c.last else { return true }
                return last == " " || last == "\n"
            default:
                let c = target.contextBefore() ?? ""
                let trimmed = c.replacingOccurrences(of: " +$", with: "", options: .regularExpression)
                if trimmed.isEmpty { return true }
                if c.hasSuffix("\n") { return true }
                guard c.hasSuffix(" "), let l = trimmed.last else { return false }
                return ".!?".contains(l)
            }
        }()
        if wantsCap, shift == .off {
            shift = .once
            shiftWasAuto = true
        } else if !wantsCap, shift == .once, shiftWasAuto {
            shift = .off
            shiftWasAuto = false
        }
    }

    private func performDelete() {
        target.deleteBackward()
        lastOwnEdit = CACurrentMediaTime()
        column = max(0, column - 1)
        if column < bellColumn - 4 { bellArmed = true }
        updateAutoShift()
        view.refreshLegends()
    }

    private func startDeleteRepeat() {
        deleteTimer?.invalidate()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.085, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.deleteCount += 1
            if self.deleteCount > 14 {
                self.deleteWord()
            } else {
                self.performDelete()
            }
            if self.useCustomSound { self.sound.play(.delete) }
            if self.useHaptics { self.midHaptic.impactOccurred(intensity: 0.45); self.midHaptic.prepare() }
        }
    }

    private func deleteWord() {
        let c = target.contextBefore() ?? ""
        guard !c.isEmpty else { return }
        var n = 0
        var seenWord = false
        for ch in c.reversed() {
            if ch == " " || ch == "\n" {
                if seenWord { break }
            } else {
                seenWord = true
            }
            n += 1
        }
        for _ in 0..<max(n, 1) { target.deleteBackward() }
        updateAutoShift()
        view.refreshLegends()
    }

    private func stopDelete() {
        deleteTimer?.invalidate()
        deleteTimer = nil
    }
}
