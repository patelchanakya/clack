import UIKit

// MARK: - Key view

final class KeyView: UIView {
    let spec: KeySpec
    private let imageView = UIImageView()
    private let legendView = UIImageView()
    /// Window reflection on the glass dome, over the legend (legend sits under the glass).
    private let glintView = UIImageView()
    /// Lamp inside a translucent cap (themes with lit keys): between the cap and its legend.
    let glowView = UIImageView()
    /// Row on its page (some themes colour-code rows).
    var row = 0
    /// Per-key imperfection: where the legend was printed (rotation, offset). Identity by default.
    var legendJitter: CGAffineTransform = .identity { didSet { applyLegendWear() } }
    /// How bright this key's lamp gets (lamps vary).
    var glowPeak: CGFloat = 1
    /// Release fade of the lamp, seconds.
    var glowFade: TimeInterval = 0.45
    var faceFrame: CGRect = .zero
    var hitFrame: CGRect = .zero
    var leverX: CGFloat { faceFrame.midX }
    private var unit: CGFloat = 1
    private var images: KeyRenderer.KeyImages?
    var renderer: KeyRenderer = .shared(.typewriter)
    private var legendKey = ""
    private(set) var isPressed = false
    /// Mechanical's moving switch parts (nil for other themes).
    private var rig: MechanicalRig?
    /// Stable per-key number (page and position), so per-key variation never reshuffles.
    var gridSeed = 0
    /// Held down by a latch (a register's shift), whatever the finger does.
    private(set) var isHeld = false
    /// Plunger stems under the cap (register theme): one per end of a pill.
    private var stemViews: [UIImageView] = []
    /// Resting legend transform: foreshortened to the cap's tilt, and for worn themes set
    /// a fraction of a degree off true.
    private var legendBase: CGAffineTransform = .identity
    private var legendAlpha: CGFloat = 1
    var legendImage: UIImage? { legendView.image }

    init(spec: KeySpec) {
        self.spec = spec
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        glowView.alpha = 0
        for v in [imageView, glowView, legendView, glintView] {
            v.isUserInteractionEnabled = false
            addSubview(v)
        }
        legendView.contentMode = .center
        glintView.alpha = 0.8
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    required init?(coder: NSCoder) { fatalError() }

    /// `face` is the key face rect in the keyboard's coordinates.
    func layout(face: CGRect, unit: CGFloat, screenScale: CGFloat) {
        let sizeChanged = face.size != faceFrame.size || unit != self.unit
        self.unit = unit
        faceFrame = face
        let ins = renderer.insets
        frame = CGRect(x: face.minX - ins.left * unit, y: face.minY - ins.top * unit,
                       width: face.width + (ins.left + ins.right) * unit, height: face.height + (ins.top + ins.bottom) * unit)
        imageView.frame = bounds
        glintView.frame = bounds
        glowView.frame = bounds
        let faceOrigin = CGPoint(x: ins.left * unit, y: ins.top * unit)
        let legendCenter = CGPoint(x: faceOrigin.x + face.width / 2, y: faceOrigin.y + face.height * renderer.legendCenterY)
        guard sizeChanged || images == nil else {
            legendView.center = legendCenter
            rig?.layout(face: face, faceOrigin: faceOrigin, unit: unit, screenScale: screenScale, capImage: images?.up)
            layoutStems()
            return
        }
        images = renderer.keyImages(for: spec, row: row, unit: unit, screenScale: screenScale)
        legendKey = ""   // size changed: re-render legend on next setLegend
        applyImages()
        legendView.bounds = CGRect(x: 0, y: 0, width: face.width, height: face.height)
        legendView.center = legendCenter
        if rig == nil, MechanicalRig.applies(to: renderer) {
            rig = MechanicalRig(host: self, spec: spec, renderer: renderer, cap: imageView, legend: legendView, glint: glintView)
        }
        rig?.seed = gridSeed
        rig?.layout(face: face, faceOrigin: faceOrigin, unit: unit, screenScale: screenScale, capImage: images?.up)
        layoutStems(screenScale: screenScale)
    }

    /// Static plungers under the cap: the cap's down render covers more of them, so
    /// they read as sliding into their grommets.
    private func layoutStems(screenScale: CGFloat? = nil) {
        guard renderer.theme == .cashRegister, CashRegisterDetail.current.contains(.stems),
              let img = renderer.part("cr_stem", unit: unit, screenScale: screenScale ?? (window?.screen.scale ?? UIScreen.main.scale))
        else { stemViews.forEach { $0.removeFromSuperview() }; stemViews = []; return }
        let xs = spec.width > 1.05 ? [faceFrame.minX + faceFrame.height / 2, faceFrame.maxX - faceFrame.height / 2] : [faceFrame.midX]
        while stemViews.count < xs.count { let v = UIImageView(); insertSubview(v, at: 0); stemViews.append(v) }
        while stemViews.count > xs.count { stemViews.removeLast().removeFromSuperview() }
        let p = RegisterParts.stem
        for (v, x) in zip(stemViews, xs) {
            v.image = img
            v.frame = CGRect(x: x + CGFloat(p.x0) * unit - frame.minX, y: faceFrame.midY - CGFloat(p.u1) * unit - frame.minY,
                             width: img.size.width, height: img.size.height)
        }
    }

    /// New theme: forget cached images so the next layout and legend pass redraw.
    func setRenderer(_ r: KeyRenderer) {
        renderer = r
        images = nil
        isHeld = false
        isPressed = false
        legendKey = ""
        faceFrame = .zero
        rig?.uninstall()
        rig = nil
    }

    /// Cheap when nothing changed: compares a key before touching any view.
    func setLegend(text: String?, symbolName: String?, screenScale: CGFloat) {
        let k = "\(text ?? "")|\(symbolName ?? "")"
        guard k != legendKey, faceFrame.height > 0 else { return }
        legendKey = k
        accessibilityLabel = text ?? Self.spokenName(symbolName) ?? (spec.kind == .space ? "space" : nil)
        let d = faceFrame.height
        let pill = spec.width > 1.05
        let size = (symbolName != nil ? d * 0.42 : (pill ? d * 0.34 : d * 0.5)) * renderer.legendScale
        legendView.image = renderer.legendImage(text: text, symbol: symbolName, pointSize: size,
                                                font: Self.legendFont(size: size, name: ThemeSpec.spec(renderer.theme).legendFontName),
                                                screenScale: screenScale, color: renderer.legendColor(for: spec, row: row))
        applyLegendWear()
    }

    /// Resting legend pose: the per-key print jitter (Arcade); register keys add the
    /// 34 degree face tilt, and worn register keys sit slightly off true with the
    /// most-struck letters faded.
    private func applyLegendWear() {
        var t = legendJitter
        var a: CGFloat = 1
        if renderer.theme == .cashRegister {
            if CashRegisterDetail.current.contains(.wear), case .char(let c) = spec.kind {
                let h = c.unicodeScalars.reduce(11) { ($0 &* 131 &+ Int($1.value)) & 0xffff }
                t = t.concatenating(CGAffineTransform(rotationAngle: (CGFloat(h % 9) - 4) * 0.006))
                a = "etaoinshr".contains(c.lowercased()) ? 0.84 : 0.96
            }
            t = t.concatenating(CGAffineTransform(scaleX: 1, y: cos(34 * .pi / 180)))
        }
        legendBase = t
        legendAlpha = a
        guard rig == nil else { return }   // Mechanical's rig poses its own legend
        legendView.transform = visuallyDown ? legendBase.concatenating(CGAffineTransform(translationX: 0, y: renderer.pressDrop * unit)) : legendBase
        legendView.alpha = visuallyDown ? legendAlpha * 0.88 : legendAlpha
    }

    private var visuallyDown: Bool { isPressed || isHeld }

    /// Latch the key down (or let it spring back) independent of touches.
    func setHeld(_ held: Bool) {
        guard held != isHeld else { return }
        let was = visuallyDown
        isHeld = held
        if visuallyDown != was { showDown(visuallyDown) }
    }

    /// Press is instant (the eye reads any delay as lag); release eases back over
    /// a few frames like a spring-loaded key returning.
    /// `touchX`: where the finger landed, in this view (wide Mechanical keys tilt toward it).
    func setPressed(_ pressed: Bool, touchX: CGFloat? = nil) {
        guard pressed != isPressed else { return }
        let was = visuallyDown
        isPressed = pressed
        if let rig { rig.setPressed(pressed, touchX: touchX); return }
        if visuallyDown != was { showDown(visuallyDown) }
    }

    private func showDown(_ pressed: Bool) {
        let drop = renderer.pressDrop * unit
        if pressed {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            imageView.layer.removeAllAnimations()
            glintView.layer.removeAllAnimations()
            legendView.layer.removeAllAnimations()
            applyImages()
            legendView.transform = legendBase.concatenating(CGAffineTransform(translationX: 0, y: drop))
            legendView.alpha = legendAlpha * 0.88
            if images?.litDown != nil {
                glowView.layer.removeAllAnimations()
                glowView.alpha = glowPeak
            }
            CATransaction.commit()
        } else {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.07
            imageView.layer.add(fade, forKey: "release")
            glintView.layer.add(fade, forKey: "release")
            applyImages()
            UIView.animate(withDuration: 0.07, delay: 0, options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]) {
                self.legendView.transform = self.legendBase
                self.legendView.alpha = self.legendAlpha
            }
            if images?.litUp != nil {
                // the lamp's afterglow outlasts the plunger's return
                UIView.animate(withDuration: glowFade, delay: 0, options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]) {
                    self.glowView.alpha = 0
                }
            }
        }
    }

    /// The plate flexing under a neighbour's press (Mechanical).
    func flex(_ points: CGFloat) { rig?.flex(points) }
    var hasRig: Bool { rig != nil }

    private func applyImages() {
        guard let images else { return }
        imageView.image = visuallyDown ? images.down : images.up
        glintView.image = visuallyDown ? images.glintDown : images.glintUp
        glowView.image = visuallyDown ? images.litDown : images.litUp
    }

    /// VoiceOver outlines the key face, not the shadow margin around it.
    override var accessibilityFrame: CGRect {
        get { guard let sv = superview else { return super.accessibilityFrame }
              return UIAccessibility.convertToScreenCoordinates(faceFrame, in: sv) }
        set { super.accessibilityFrame = newValue }
    }

    private static func spokenName(_ symbol: String?) -> String? {
        switch symbol {
        case "shift", "shift.fill": return "shift"
        case "capslock.fill": return "caps lock"
        case "delete.left": return "delete"
        case "return": return "return"
        case "globe": return "next keyboard"
        default: return nil
        }
    }

    static func legendFont(size: CGFloat, name: String = "Futura-Medium") -> UIFont {
        // The theme's own face, then Futura (reads like vintage key legends), then SF Rounded.
        if let f = UIFont(name: name, size: size) ?? UIFont(name: "Futura-Medium", size: size) { return f }
        let base = UIFont.systemFont(ofSize: size, weight: .medium)
        if let d = base.fontDescriptor.withDesign(.rounded) { return UIFont(descriptor: d, size: size) }
        return base
    }
}

// MARK: - Mechanism layer: key levers over the system's keyboard glass

private final class PlateView: UIView {
    var levers: [(x: CGFloat, from: CGFloat, to: CGFloat)] = [] { didSet { setNeedsDisplay() } }
    var palette = KeyRenderer.shared(.typewriter).palette(dark: false) { didSet { setNeedsDisplay() } }
    /// Theme extras drawn on the glass under everything (Mechanical's dust).
    var decorate: ((CGContext) -> Void)? { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        contentMode = .redraw
        isOpaque = false            // the system glass must show through
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(palette.tint.cgColor)
        ctx.fill(bounds)
        // key levers: thin steel wires running back to the typebars
        for l in levers {
            ctx.setStrokeColor(palette.leverShadow.cgColor)
            ctx.setLineWidth(2.6)
            ctx.move(to: CGPoint(x: l.x + 1.6, y: l.from + 1))
            ctx.addLine(to: CGPoint(x: l.x + 1.6, y: l.to + 1))
            ctx.strokePath()
            ctx.setStrokeColor(palette.leverCore.cgColor)
            ctx.setLineWidth(1.8)
            ctx.move(to: CGPoint(x: l.x, y: l.from))
            ctx.addLine(to: CGPoint(x: l.x, y: l.to))
            ctx.strokePath()
            ctx.setStrokeColor(palette.leverHighlight.cgColor)
            ctx.setLineWidth(0.5)
            ctx.move(to: CGPoint(x: l.x - 0.45, y: l.from))
            ctx.addLine(to: CGPoint(x: l.x - 0.45, y: l.to))
            ctx.strokePath()
        }
        decorate?(ctx)
    }
}

// MARK: - Keyboard view

protocol KeyboardViewDelegate: AnyObject {
    func keyDown(_ key: KeySpec)
    func keyCommit(_ key: KeySpec)
    func keyUp(_ key: KeySpec)
}

public final class KeyboardView: UIInputView, UIInputViewAudioFeedback {
    weak var delegate: KeyboardViewDelegate?
    public var enableInputClicksWhenVisible: Bool { true }

    private let plate = PlateView()
    /// Mechanical's case rail (badge, screws, lock lights); nil for other themes.
    private var mechCase: MechanicalCase?
    /// Register theme only: window, flags, bell, crank, rails.
    private var register: RegisterMechanismView?
    /// Arcade control-panel deck and its moving parts (`Mechanism.panel` themes only).
    private var panel: ArcadePanel?
    /// The theme's images. Set before the first layout; `setRenderer` swaps themes.
    public private(set) var renderer: KeyRenderer = .shared(.typewriter)
    private var bars: [UIImageView] = []
    /// The theme's moving machinery, if it has any (see `KeyboardRig`).
    private var rig: KeyboardRig?
    /// Every page's keys are built once and kept; switching pages only toggles visibility.
    private var pages: [KeyboardPage: (rows: [[KeySpec]], keys: [KeyView])] = [:]
    private var keys: [KeyView] = []
    private var rows: [[KeySpec]] = []
    private(set) var page: KeyboardPage = .letters
    private var showGlobe = false
    private var lastSize: CGSize = .zero
    private var legendProvider: ((KeySpec) -> (String?, String?))?
    private var screenScale: CGFloat { window?.screen.scale ?? UIScreen.main.scale }

    /// What the host app asked for (Spotlight and some apps force dark). `.default`
    /// means "follow the phone's light/dark setting".
    public var requestedAppearance: UIKeyboardAppearance = .default { didSet { applyAppearance() } }
    private var isDark: Bool?

    private func resolvedDark() -> Bool {
        switch requestedAppearance {
        case .dark: return true
        case .light: return false
        default: return traitCollection.userInterfaceStyle == .dark
        }
    }

    public func refreshAppearance() { applyAppearance() }

    private func applyAppearance() {
        let dark = resolvedDark()
        guard dark != isDark else { return }
        isDark = dark
        let pal = renderer.palette(dark: dark)
        plate.palette = pal
        if lastSize.width > 0 {
            let img = renderer.typebarImage(height: metrics.barHeight, screenScale: screenScale, lift: pal.barLift)
            bars.forEach { $0.image = img }
        }
        rig?.setDark(dark)
        if lastSize.width > 0 { layoutRig() }
    }

    /// Switch themes. Off the press path: called when the keyboard appears.
    public func setRenderer(_ r: KeyRenderer) {
        guard r !== renderer || pages.isEmpty else { return }
        renderer = r
        pages.values.forEach { $0.keys.forEach { $0.setRenderer(r) } }
        installRig()
        if ThemeSpec.spec(r.theme).mechanism == .register {
            if register == nil {
                let m = RegisterMechanismView()
                insertSubview(m, aboveSubview: plate)
                register = m
            }
        } else {
            register?.removeFromSuperview()
            register = nil
        }
        installPanel()
        isDark = nil
        applyAppearance()
        lastSize = .zero
        setNeedsLayout()
    }

    /// Active touches → key currently under that finger.
    private var tracked: [ObjectIdentifier: KeyView] = [:]
    /// Touches already committed by rollover (a newer touch landed first).
    private var committed: Set<ObjectIdentifier> = []

    static let barCount = 22

    init(width: CGFloat = UIScreen.main.bounds.width) {
        super.init(frame: CGRect(x: 0, y: 0, width: width, height: Self.height(forWidth: width)), inputViewStyle: .keyboard)
        allowsSelfSizing = false
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
        addSubview(plate)
        for _ in 0..<Self.barCount {
            let b = UIImageView()
            b.layer.anchorPoint = CGPoint(x: 0.5, y: 1)
            addSubview(b)
            bars.append(b)
        }
        backgroundColor = .clear
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (v: KeyboardView, _: UITraitCollection) in
            v.applyAppearance()
        }
        installRig()
        applyAppearance()
    }

    public required init?(coder: NSCoder) { fatalError() }

    private func installRig() {
        rig?.tearDown()
        pages.values.forEach { $0.keys.forEach { $0.layer.sublayerTransform = CATransform3DIdentity } }
        rig = nil
        guard renderer.theme == .typewriter else { return }
        let r = TypewriterRig(renderer: renderer)
        r.setDark(resolvedDark())
        insertSubview(r, aboveSubview: plate)
        rig = r
    }

    private func layoutRig() {
        guard let rig, bounds.width > 0 else { return }
        let m = metrics
        rig.layout(RigGeometry(bounds: bounds, firstRowY: m.firstRowY, pitch: m.pitch, d: m.d, screenScale: screenScale),
                   pages: Array(pages.values), visible: keys)
    }

    /// Carriage position in characters since the last return (typewriter scale).
    public func setCarriage(column: Int) { rig?.setCarriage(column: column) }

    var currentRig: KeyboardRig? { rig }
    var allPages: [(rows: [[KeySpec]], keys: [KeyView])] { Array(pages.values) }

    /// The margin bell rang.
    public func ringBell() { rig?.ringBell() }

    private func installPanel() {
        let wants = ThemeSpec.spec(renderer.theme).mechanism == .panel
        if wants, panel == nil {
            let p = ArcadePanel(renderer: renderer)
            insertSubview(p.under, aboveSubview: plate)
            addSubview(p.over)
            panel = p
        } else if !wants, let p = panel {
            p.under.removeFromSuperview()
            p.over.removeFromSuperview()
            panel = nil
        }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        disableSystemGestureDelays()

    }

    /// iOS holds back touches near the screen edges while it decides whether they
    /// are system gestures, which makes Q, A, P, L and delete feel late. Keyboards
    /// must not wait for that.
    public func disableSystemGestureDelays() {
        var v: UIView? = self
        while let cur = v {
            cur.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
            v = cur.superview
        }
        window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    }

    /// Same height as Apple's keyboard (measured on iOS 27 iPhones), so switching
    /// between them never resizes the panel and the host app never jumps.
    public static func height(forWidth w: CGFloat) -> CGFloat {
        w >= 385 ? 225 : 216
    }

    private struct Metrics { let side, cell, d, pitch, firstRowY, barHeight: CGFloat }

    private var hasTypebars: Bool { ThemeSpec.spec(renderer.theme).mechanism == .typebars }
    private var hasTopMechanism: Bool { ThemeSpec.spec(renderer.theme).hasTopMechanism }

    private var style: KeyCapStyle { ThemeSpec.spec(renderer.theme).keyShape }

    /// Key face size. Round caps are as wide as they are tall (pills grow sideways);
    /// square caps fill a little more of the cell, like a real keyboard's 1u pitch.
    /// Every key leaves the same gap to its neighbour whatever its width.
    static func faceSize(widthUnits: CGFloat, cell: CGFloat, style: KeyCapStyle) -> CGSize {
        let d = cell * 0.86
        let gap = style == .square ? cell * 0.08 : cell - d
        return CGSize(width: widthUnits * cell - gap, height: d)
    }

    /// Row placement. Typebar themes keep room above the keys for the bars; others
    /// spread their rows over the panel, bottom row in the same place either way.
    static func rowMetrics(width w: CGFloat, typebars: Bool) -> (pitch: CGFloat, firstRowY: CGFloat) {
        let cell = (w - 6) / KeyboardLayout.columns
        let d = cell * 0.86
        let h = height(forWidth: w)
        let bottomPad: CGFloat = 10
        let pitch = typebars
            ? min(d * 1.24, (h - bottomPad - d / 2 - 6 - d * 1.3) / 3)
            : min(d * 1.45, (h - bottomPad - d - 14) / 3)
        return (pitch, h - bottomPad - d / 2 - 3 * pitch)
    }

    private static func metrics(width w: CGFloat, typebars: Bool) -> Metrics {
        let side: CGFloat = 3
        let cell = (w - 2 * side) / KeyboardLayout.columns
        let d = cell * 0.86
        let (pitch, firstRowY) = rowMetrics(width: w, typebars: typebars)
        return Metrics(side: side, cell: cell, d: d, pitch: pitch, firstRowY: firstRowY, barHeight: firstRowY - 6)
    }

    func configure(page: KeyboardPage, showGlobe: Bool, legends: @escaping (KeySpec) -> (String?, String?)) {
        legendProvider = legends
        if showGlobe != self.showGlobe || pages.isEmpty {
            // layout set changed: rebuild every page once
            self.showGlobe = showGlobe
            cancelAllTouches()
            pages.values.forEach { $0.keys.forEach { $0.removeFromSuperview() } }
            pages = [:]
            for p in [KeyboardPage.letters, .numbers, .symbols] {
                let r = KeyboardLayout.rows(for: p, showGlobe: showGlobe)
                let k = r.enumerated().flatMap { (i, row) in row.map { s -> KeyView in
                    let v = KeyView(spec: s); v.row = i; return v } }
                for (i, v) in k.enumerated() { v.renderer = renderer; v.gridSeed = (p == .letters ? 0 : p == .numbers ? 100 : 200) + i }
                k.forEach { $0.isHidden = true; addSubview($0) }  // later rows on top: nearer the viewer
                pages[p] = (r, k)
            }
            if let o = panel?.over { bringSubviewToFront(o) }
            lastSize = .zero
            self.page = page
            showPage()
            setNeedsLayout()
            layoutIfNeeded()
        } else if page != self.page {
            cancelAllTouches()
            self.page = page
            showPage()
        }
        refreshLegends()
    }

    private func showPage() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (p, v) in pages { v.keys.forEach { $0.isHidden = p != page } }
        rows = pages[page]?.rows ?? []
        keys = pages[page]?.keys ?? []
        plate.levers = hasTypebars && rig?.drawsTypebars != true ? levers(for: keys, rows: rows) : []
        rig?.show(keys: keys)
        register?.placeLatch(shiftFace: keys.first { $0.spec.kind == .shift }?.faceFrame)
        panel?.show(keys: keys)
        CATransaction.commit()
    }

    func refreshLegends() {
        guard let legendProvider else { return }
        let scale = screenScale
        var shift = RigShift.off
        for k in keys {
            let (text, sym) = legendProvider(k.spec)
            k.setLegend(text: text, symbolName: sym, screenScale: scale)
            if k.spec.kind == .shift {
                shift = sym == "capslock.fill" ? .locked : sym == "shift.fill" ? .once : .off
                mechCase?.setCapsLock(sym == "capslock.fill")
            }
            // a register's shift stays down while it's on; caps lock drops the lock dog
            if let register, k.spec.kind == .shift, CashRegisterDetail.current.contains(.latch) {
                k.setHeld(sym == "shift.fill" || sym == "capslock.fill")
                register.setLocked(sym == "capslock.fill")
            }
        }
        rig?.setShift(shift)
    }

    private var metrics: Metrics { Self.metrics(width: bounds.width, typebars: hasTopMechanism) }

    private func levers(for keys: [KeyView], rows: [[KeySpec]]) -> [(x: CGFloat, from: CGFloat, to: CGFloat)] {
        guard bounds.width > 0 else { return [] }
        let m = metrics
        var out: [(x: CGFloat, from: CGFloat, to: CGFloat)] = []
        var idx = 0
        for (r, row) in rows.enumerated() {
            for spec in row {
                let k = keys[idx]; idx += 1
                if r > 0, case .char = spec.kind { out.append((k.faceFrame.midX, k.faceFrame.midY, m.firstRowY - m.d * 0.1)) }
            }
        }
        return out
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        if plate.frame != bounds { plate.frame = bounds }   // height can change without width
        // laid out at the real width before the first frame, so the panel never shows empty.
        // Height counts too: iOS first sizes the keyboard at screen height, then at its own,
        // and full-height decorations (Arcade's deck, the register) must follow it.
        guard bounds.size != lastSize || lastSize == .zero, bounds.width > 0 else { return }
        #if CLACK_PERF
        let tl = CACurrentMediaTime(); defer { NSLog("CLACKPERF layout %.2f ms", (CACurrentMediaTime() - tl) * 1000) }
        #endif
        lastSize = bounds.size
        let W = bounds.width
        let m = metrics
        let unit = m.d / 2
        let scale = screenScale
        plate.frame = bounds

        // typebars: an arced row whose shanks disappear behind the first key row
        let barImg = renderer.typebarImage(height: m.barHeight, screenScale: scale,
                                           lift: renderer.palette(dark: resolvedDark()).barLift)
        let n = CGFloat(Self.barCount)
        for (i, b) in bars.enumerated() {
            b.image = barImg
            b.bounds = CGRect(origin: .zero, size: barImg.size)
            let t = (CGFloat(i) + 0.5) / n
            let x = W * 0.07 + W * 0.86 * t
            let arc = pow((t - 0.5) * 2, 2) * m.d * 0.28
            b.center = CGPoint(x: x, y: m.firstRowY + arc)   // anchor is bottom-centre
        }

        for (_, pg) in pages {
            var idx = 0
            for (r, row) in pg.rows.enumerated() {
                let units = row.reduce(0) { $0 + $1.width }
                var x = m.side + (KeyboardLayout.columns - units) / 2 * m.cell
                let cy = m.firstRowY + CGFloat(r) * m.pitch
                let bandTop = r == 0 ? 0 : cy - m.pitch / 2
                let bandBottom = r == pg.rows.count - 1 ? bounds.height : cy + m.pitch / 2
                for (c, spec) in row.enumerated() {
                    let k = pg.keys[idx]; idx += 1
                    let cellW = spec.width * m.cell
                    let fs = Self.faceSize(widthUnits: spec.width, cell: m.cell, style: style)
                    let face = CGRect(x: x + (cellW - fs.width) / 2, y: cy - fs.height / 2, width: fs.width, height: fs.height)
                    k.layout(face: face, unit: unit, screenScale: scale)
                    let hx0 = c == 0 ? 0 : x
                    let hx1 = c == row.count - 1 ? W : x + cellW
                    k.hitFrame = CGRect(x: hx0, y: bandTop, width: hx1 - hx0, height: bandBottom - bandTop)
                    x += cellW
                }
            }
        }
        let rigBars = rig?.drawsTypebars == true
        plate.levers = hasTypebars && !rigBars ? levers(for: keys, rows: rows) : []
        bars.forEach { $0.isHidden = !hasTypebars || rigBars }
        layoutRig()
        layoutMechanicalCase(unit: unit, scale: scale)
        if let register {
            register.frame = bounds
            register.layout(renderer: renderer,
                            geometry: .init(side: m.side, cell: m.cell, unit: unit, firstRowY: m.firstRowY, pitch: m.pitch, rows: rows.count),
                            width: W, screenScale: scale)
            register.placeLatch(shiftFace: keys.first { $0.spec.kind == .shift }?.faceFrame)
        }
        panel?.layout(bounds: bounds, pages: pages.map { $0.value.keys }, visible: keys,
                      firstRowTop: m.firstRowY - m.d / 2, unit: unit, screenScale: scale)
        // visible page now; the other pages right after this frame, so a page
        // switch never renders text and the keyboard's first frame stays fast
        refreshLegends()
        DispatchQueue.main.async { [weak self] in
            guard let self, let legendProvider = self.legendProvider else { return }
            for (p, pg) in self.pages where p != self.page { for k in pg.keys {
                let (text, sym) = legendProvider(k.spec)
                k.setLegend(text: text, symbolName: sym, screenScale: scale)
            } }
        }
    }

    // MARK: Mechanical extras

    private var isMechanical: Bool { MechanicalRig.applies(to: renderer) }
    /// Whether the case's caps lock light is on (Mechanical).
    var capsLockLit: Bool { mechCase?.capsLock ?? false }

    /// Case rail above the top row and dust on the glass; removed for other themes.
    private func layoutMechanicalCase(unit: CGFloat, scale: CGFloat) {
        let wantsCase = isMechanical && MechanicalDetail.enabled.contains(.caseRail)
        if wantsCase, mechCase == nil {
            let c = MechanicalCase()
            insertSubview(c, aboveSubview: plate)
            mechCase = c
        } else if !wantsCase {
            mechCase?.removeFromSuperview()
            mechCase = nil
        }
        if let mechCase {
            mechCase.frame = bounds
            mechCase.layout(width: bounds.width, top: 6, inset: 18, unit: unit, scale: scale, renderer: renderer)
        }
        if isMechanical {
            let faces = (pages[.letters]?.keys ?? []).map(\.faceFrame)
            plate.decorate = { [weak self] ctx in
                guard let self else { return }
                MechanicalDust.draw(in: ctx, bounds: self.bounds, faces: faces, unit: unit, dark: self.isDark ?? false)
            }
        } else {
            plate.decorate = nil
        }
    }

    /// A press flexes the plate: switches near it dip a fraction, more for a harder
    /// (larger) touch.
    private func flexPlate(around k: KeyView, touch: UITouch) {
        guard k.hasRig, MechanicalDetail.enabled.contains(.motion) else { return }
        let hard = max(0.4, min(1, (touch.majorRadius - 5) / 15))
        let reach = metrics.cell * 1.6
        let c = CGPoint(x: k.faceFrame.midX, y: k.faceFrame.midY)
        for o in keys where o !== k {
            let d = hypot(o.faceFrame.midX - c.x, (o.faceFrame.midY - c.y) * 1.2)
            guard d < reach else { continue }
            o.flex((1 - d / reach) * 0.6 * hard)
        }
    }

    // MARK: typebar strike

    func strikeTypebar(for key: KeyView) {
        guard case .char = key.spec.kind, bounds.width > 0, hasTypebars, rig?.drawsTypebars != true else { return }
        let W = bounds.width
        let rowIndex = Int(((key.faceFrame.midY - metrics.firstRowY) / metrics.pitch).rounded())
        var t = (key.leverX - W * 0.07) / (W * 0.86)
        t += CGFloat(rowIndex) * 0.013   // neighbouring rows use different bars
        let bar = bars[max(0, min(bars.count - 1, Int(t * CGFloat(bars.count))))]
        // swing up toward the printing point at top centre, rebound, settle
        let lean = (W / 2 - bar.center.x) / W
        let strike = CATransform3DMakeAffineTransform(CGAffineTransform(rotationAngle: lean * 0.9).scaledBy(x: 1, y: 0.6))
        let rebound = CATransform3DMakeAffineTransform(CGAffineTransform(rotationAngle: -lean * 0.12).scaledBy(x: 1, y: 1.04))
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [CATransform3DIdentity, strike, rebound, CATransform3DIdentity].map { NSValue(caTransform3D: $0) }
        a.keyTimes = [0, 0.18, 0.55, 1]
        a.timingFunctions = [CAMediaTimingFunction(name: .easeIn), CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        a.duration = 0.26
        bar.layer.add(a, forKey: "strike")
    }

    /// The drawer springs open: the whole register kicks down and settles.
    private func joltDrawer() {
        guard CashRegisterDetail.current.contains(.jolt) else { return }
        let a = CAKeyframeAnimation(keyPath: "sublayerTransform.translation.y")
        a.values = [0, 1.6, -0.6, 0.25, 0]
        a.keyTimes = [0, 0.18, 0.45, 0.72, 1]
        a.duration = 0.22
        layer.add(a, forKey: "jolt")
    }

    // MARK: touches

    private func key(at p: CGPoint) -> KeyView? {
        keys.first { $0.hitFrame.contains(p) }
    }

    /// Keys strike on touch-down, like a typewriter: the letter, sound, haptic and
    /// typebar all happen the instant the finger lands, and a touch the system later
    /// cancels can never lose a letter. Only the globe acts on release (iOS convention).
    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        #if CLACK_PERF
        let t0 = CACurrentMediaTime(); defer { NSLog("CLACKPERF down %.2f ms", (CACurrentMediaTime() - t0) * 1000) }
        #endif
        for t in touches {
            guard let k = key(at: t.location(in: self)) else { continue }
            let id = ObjectIdentifier(t)
            tracked[id] = k
            delegate?.keyDown(k.spec)     // sound + haptic first: audio has the longest path
            let at = t.location(in: k)
            k.setPressed(true, touchX: at.x)
            rig?.press(k, at: at)
            panel?.press(k)
            strikeTypebar(for: k)
            flexPlate(around: k, touch: t)
            if let register {
                register.strike(k)
                if k.spec.kind == .ret { joltDrawer() }
            }
            if k.spec.kind != .globe {
                delegate?.keyCommit(k.spec)
                committed.insert(id)
            }
        }
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        #if CLACK_PERF
        let t0 = CACurrentMediaTime(); defer { NSLog("CLACKPERF up %.2f ms", (CACurrentMediaTime() - t0) * 1000) }
        #endif
        for t in touches {
            let id = ObjectIdentifier(t)
            guard let k = tracked.removeValue(forKey: id) else { continue }
            k.setPressed(false)
            rig?.release(k)
            panel?.release(k)
            if committed.remove(id) == nil { delegate?.keyCommit(k.spec) }
            delegate?.keyUp(k.spec)
        }
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let id = ObjectIdentifier(t)
            guard let k = tracked.removeValue(forKey: id) else { continue }
            committed.remove(id)
            k.setPressed(false)
            rig?.release(k)
            panel?.release(k)
            delegate?.keyUp(k.spec)
        }
    }

    private func cancelAllTouches() {
        for (_, k) in tracked {
            k.setPressed(false)
            rig?.release(k)
            panel?.release(k)
            delegate?.keyUp(k.spec)
        }
        tracked.removeAll()
        committed.removeAll()
    }
}
