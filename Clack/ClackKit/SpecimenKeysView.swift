import UIKit

/// A theme's keys shown as an object on the Shelf: they press, strike and sound like the
/// keyboard's, but they type nothing. People always type on the real keyboard extension.
public final class SpecimenKeysView: UIView {
    public enum Key: Equatable {
        case char(String)
        case shift
        case delete
        case space(units: CGFloat)
    }

    public let theme: ThemeID
    public var rows: [[Key]] = [] { didSet { rebuild() } }
    /// Key face diameter in points.
    public var diameter: CGFloat = 26 { didSet { setNeedsLayout() } }
    public var gap: CGFloat = 6 { didSet { setNeedsLayout() } }
    public var rowGap: CGFloat = 5 { didSet { setNeedsLayout() } }
    /// Horizontal offset per row away from the middle, like a typewriter's stepped rows.
    public var stagger: CGFloat = 0 { didSet { setNeedsLayout() } }
    public var showsBars = true { didSet { setNeedsLayout() } }
    /// Lightens dark typebars on a dark stage.
    public var barLift: CGFloat = 0 { didSet { setNeedsLayout() } }
    public var onStrike: (() -> Void)?

    private let renderer: KeyRenderer
    private let sound: SoundEngine
    private let haptic = UIImpactFeedbackGenerator(style: .rigid)
    private var keys: [(view: KeyView, row: Int)] = []
    private var bars: [UIImageView] = []
    private var tracked: [ObjectIdentifier: KeyView] = [:]

    public init(theme: ThemeID) {
        renderer = .shared(theme)
        self.theme = renderer.theme
        sound = SoundEngine(theme: renderer.theme, mode: .app)
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError() }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { sound.start(); haptic.prepare() } else { sound.stop() }
    }

    /// Plays one strike as if a key were pressed (for animations like keys landing).
    public func playStrike() { sound.play(.key) }

    /// Muffled, as heard through a closed box.
    public var muffled: Bool {
        get { sound.muffled }
        set { sound.muffled = newValue }
    }

    private func spec(_ k: Key) -> KeySpec {
        switch k {
        case .char(let s): return KeySpec(kind: .char(s), width: 1)
        case .shift: return KeySpec(kind: .shift, width: 1)
        case .delete: return KeySpec(kind: .delete, width: 1)
        case .space(let u): return KeySpec(kind: .space, width: u)
        }
    }

    private func rebuild() {
        keys.forEach { $0.view.removeFromSuperview() }
        bars.forEach { $0.removeFromSuperview() }
        keys = []; bars = []
        for (r, row) in rows.enumerated() {
            for k in row {
                let v = KeyView(spec: spec(k))
                v.renderer = renderer
                keys.append((v, r))
            }
        }
        if ThemeSpec.spec(theme).mechanism == .typebars {
            for _ in rows.first ?? [] {
                let b = UIImageView()
                b.layer.anchorPoint = CGPoint(x: 0.5, y: 1)
                addSubview(b)
                bars.append(b)
            }
        }
        keys.forEach { addSubview($0.view) }   // later rows on top: nearer the viewer
        setNeedsLayout()
    }

    /// Height the rows need at the current diameter (typebars included).
    public var contentHeight: CGFloat {
        let n = CGFloat(rows.count)
        return topRoom + n * diameter + max(0, n - 1) * rowGap + diameter * 0.3
    }

    private var hasBars: Bool { showsBars && !bars.isEmpty }
    private var topRoom: CGFloat { hasBars ? diameter * 1.25 : 0 }

    public override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, !rows.isEmpty else { return }
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let style = ThemeSpec.spec(theme).keyShape
        let cell = diameter / 0.86
        let unit = diameter / 2
        let pitchX = diameter + gap
        var i = 0
        let barImg = hasBars ? renderer.typebarImage(height: diameter * 1.9, screenScale: scale, lift: barLift) : nil
        for (r, row) in rows.enumerated() {
            let widths = row.map { spec($0).width }
            let rowW = widths.reduce(0) { $0 + $1 * pitchX } - gap
            var x = (bounds.width - rowW) / 2 + (CGFloat(r) - CGFloat(rows.count - 1) / 2) * stagger
            let y = topRoom + CGFloat(r) * (diameter + rowGap)
            for (c, w) in widths.enumerated() {
                let fs = KeyboardView.faceSize(widthUnits: w, cell: cell, style: style)
                let faceW = w == 1 ? (style == .square ? fs.width * diameter / fs.height : diameter) : w * pitchX - gap
                let face = CGRect(x: x, y: y, width: faceW, height: diameter)
                let kv = keys[i].view
                kv.layout(face: face, unit: unit, screenScale: scale)
                let (text, sym) = legend(for: kv.spec)
                kv.setLegend(text: text, symbolName: sym, screenScale: scale)
                if r == 0, hasBars, c < bars.count, let barImg {
                    let b = bars[c]
                    b.image = barImg
                    let bh = diameter * 1.9, bw = bh * barImg.size.width / max(barImg.size.height, 1)
                    b.bounds = CGRect(x: 0, y: 0, width: bw, height: bh)
                    b.center = CGPoint(x: face.midX, y: face.midY)
                    b.isHidden = false
                }
                x += w * pitchX
                i += 1
            }
        }
        bars.forEach { $0.isHidden = !hasBars }
    }

    private func legend(for s: KeySpec) -> (String?, String?) {
        switch s.kind {
        case .char(let c): return (theme == .typewriter ? c.uppercased() : c.lowercased(), nil)
        case .shift: return (nil, "shift")
        case .delete: return (nil, "delete.left")
        default: return (nil, nil)
        }
    }

    // MARK: touches

    private func key(at p: CGPoint) -> KeyView? {
        keys.map(\.view).last { $0.faceFrame.insetBy(dx: -gap / 2, dy: -rowGap / 2).contains(p) }
    }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let k = key(at: t.location(in: self)) else { continue }
            tracked[ObjectIdentifier(t)] = k
            press(k)
        }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { release(touches) }
    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { release(touches) }

    private func release(_ touches: Set<UITouch>) {
        for t in touches { tracked.removeValue(forKey: ObjectIdentifier(t))?.setPressed(false) }
    }

    private func press(_ k: KeyView) {
        k.setPressed(true)
        let cls: SoundClass
        switch k.spec.kind {
        case .space: cls = .space
        case .delete: cls = .delete
        case .shift: cls = .shift
        default: cls = .key
        }
        sound.play(cls)
        haptic.impactOccurred(intensity: 0.8)
        haptic.prepare()
        onStrike?()
        if hasBars, case .char = k.spec.kind,
           let idx = keys.firstIndex(where: { $0.view === k }) {
            let col = keys[idx].row == 0 ? idx : Int.random(in: 0..<bars.count)
            strike(bars[min(col, bars.count - 1)])
        }
    }

    private func strike(_ bar: UIImageView) {
        let a = CAKeyframeAnimation(keyPath: "transform")
        let up = CATransform3DMakeAffineTransform(CGAffineTransform(translationX: 0, y: -diameter * 0.25).rotated(by: -0.05))
        a.values = [CATransform3DIdentity, up, CATransform3DIdentity].map { NSValue(caTransform3D: $0) }
        a.keyTimes = [0, 0.3, 1]
        a.duration = 0.16
        bar.layer.add(a, forKey: "strike")
    }
}
