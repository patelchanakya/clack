import UIKit

// MARK: - Strip-back switches

/// Every piece of Mechanical's "it's actually real" detail, as flags. Remove a flag from
/// `enabled` to strip that detail back; nothing else needs to change.
public struct MechanicalDetail: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// Switch housing under each cap, the blue slider tab riding down its slot, and the
    /// steel click leaf that flicks as the tab passes it.
    public static let switches = MechanicalDetail(rawValue: 1 << 0)
    /// Stabiliser inserts and wire under shift, delete, space and return; an off-centre
    /// press tilts the cap a moment before the wire levels it.
    public static let stabilizers = MechanicalDetail(rawValue: 1 << 1)
    /// Bottom-out squash, release overshoot, the plate flexing around a press, and the
    /// cap's shadow tightening as it nears the switch.
    public static let motion = MechanicalDetail(rawValue: 1 << 2)
    /// Case rail along the top edge: badge, screws, the case seam, and lock lights (the
    /// caps lock LED follows caps lock).
    public static let caseRail = MechanicalDetail(rawValue: 1 << 3)
    /// Caps are individual: slight yellowing differences, a hair of rotation, homing
    /// bumps on F and J.
    public static let capCharacter = MechanicalDetail(rawValue: 1 << 4)
    /// Dye-sublimated legends: ink soaked into the plastic, grainy rather than flat.
    public static let legendInk = MechanicalDetail(rawValue: 1 << 5)
    /// A little dust and lint on the glass between the switches.
    public static let dust = MechanicalDetail(rawValue: 1 << 6)

    public static let all: MechanicalDetail = [.switches, .stabilizers, .motion, .caseRail, .capCharacter, .legendInk, .dust]
    static let names: [(String, MechanicalDetail)] = [
        ("switches", .switches), ("stabilizers", .stabilizers), ("motion", .motion), ("caseRail", .caseRail),
        ("capCharacter", .capCharacter), ("legendInk", .legendInk), ("dust", .dust),
    ]

    /// What the keyboard shows. The owner's strip-back point.
    nonisolated(unsafe) public static var enabled: MechanicalDetail = {
        #if DEBUG
        // debug builds: `-clackMechDetail switches,motion` (or `none`) on the app's launch,
        // mirrored through the App Group so the extension sees it too
        if let s = SetupStatus.shared?.string(forKey: debugKey) { return parse(s) }
        #endif
        return .all
    }()

    public static let debugKey = "clackMechDetail"

    public static func parse(_ s: String) -> MechanicalDetail {
        if s == "all" { return .all }
        let words = Set(s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
        return MechanicalDetail(names.filter { words.contains($0.0) }.map(\.1))
    }
}

// MARK: - Geometry (mirrors assets-src/mechanical/render_keys.py)

/// Where things are on a key, in render units (the key face is 2 units across), and how
/// they project through the 32-degree camera: a point (y, z) lands `v = y cos + z sin`
/// units above the key's centre on screen.
enum MechGeo {
    static let tilt: CGFloat = 32 * .pi / 180
    static let sinT = sin(tilt), cosT = cos(tilt)
    static func v(_ y: CGFloat, _ z: CGFloat) -> CGFloat { y * cosT + z * sinT }

    static let travel: CGFloat = 0.35                       // stroke, along z
    static var travelV: CGFloat { travel * sinT }           // the same, on screen
    static let slotHalfW: CGFloat = 0.135
    static let slotTopV = v(-0.70, -0.50)
    static let slotBottomV = v(-0.70, -1.17)
    static let leafRoot = CGPoint(x: 0.30, y: -v(-0.73, -1.16))   // screen units, +y down
    static let stabTabV = v(-0.71, -0.615)
    static let wireBarV = v(-0.86, -1.25)
    static let homingV = v(-0.66, 0.57)
    /// Stabiliser centre, in units in from the end of the cap face.
    static let stabInset: CGFloat = 0.40
    // case rail
    static let railMargin: CGFloat = 0.6        // canvas beyond the rail body each side
    static let railLEDV = v(0, -0.55)
}

// MARK: - Parts

/// Mechanical's separate moving parts, decoded on first use and resampled once per size.
/// Nothing here runs on the press path.
final class MechanicalParts {
    static let shared = MechanicalParts()
    private var cache: [String: UIImage] = [:]

    /// Decoded for each new size only; just the resampled images are kept.
    private func source(_ name: String) -> CGImage? {
        guard let url = Bundle.clackKit.url(forResource: name, withExtension: "png"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return img
    }

    /// `stretch`: resizable through the centre column, like the caps it belongs under.
    func image(_ name: String, unit: CGFloat, scale: CGFloat, renderer: KeyRenderer, stretch: Bool = false) -> UIImage? {
        let key = "\(name)-\(Int((unit * 1000).rounded()))-\(scale)-\(stretch)"
        if let i = cache[key] { return i }
        guard let cg = source(name) else { return nil }
        var i = renderer.resample(cg, unit: unit, screenScale: scale)
        if stretch {
            let half = (i.size.width - 1 / i.scale) / 2
            i = i.resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: half, bottom: 0, right: half), resizingMode: .stretch)
        }
        cache[key] = i
        return i
    }

    /// The same cap, a little more or less aged. Variant 0 is the cap as rendered.
    func agedCap(_ base: UIImage, variant: Int) -> UIImage {
        let tints: [(CGFloat, CGFloat, CGFloat)] = [(1, 1, 1), (1, 0.986, 0.958), (0.992, 0.972, 0.928), (0.985, 0.985, 0.975)]
        let t = tints[variant % tints.count]
        guard variant % tints.count != 0, let cg = base.cgImage else { return base }
        let key = "aged-\(ObjectIdentifier(base).hashValue)-\(variant % tints.count)"
        if let i = cache[key] { return i }
        let rect = CGRect(x: 0, y: 0, width: cg.width, height: cg.height)
        guard let ctx = CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return base }
        ctx.draw(cg, in: rect)
        ctx.setBlendMode(.multiply)
        ctx.setFillColor(red: t.0, green: t.1, blue: t.2, alpha: 1)
        ctx.fill(rect)
        ctx.setBlendMode(.destinationIn)
        ctx.draw(cg, in: rect)
        guard let out = ctx.makeImage() else { return base }
        let i = UIImage(cgImage: out, scale: base.scale, orientation: .up)
            .resizableImage(withCapInsets: base.capInsets, resizingMode: .stretch)
        cache[key] = i
        return i
    }

    /// Homing bar moulded into the F and J caps: a short raised ridge catching the light.
    func homingBump(unit: CGFloat, scale: CGFloat) -> UIImage {
        let key = "bump-\(Int(unit * 1000))-\(scale)"
        if let i = cache[key] { return i }
        let w = unit * 0.36, h = unit * 0.16
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = scale
        let i = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt).image { ctx in
            let c = ctx.cgContext
            let bar = CGRect(x: w * 0.06, y: h * 0.22, width: w * 0.88, height: h * 0.42)
            c.setFillColor(UIColor(white: 0, alpha: 0.2).cgColor)             // its shadow on the dish
            c.addPath(UIBezierPath(roundedRect: bar.offsetBy(dx: 0, dy: h * 0.2), cornerRadius: bar.height / 2).cgPath)
            c.fillPath()
            c.setFillColor(UIColor(red: 0.86, green: 0.8, blue: 0.66, alpha: 1).cgColor)
            c.addPath(UIBezierPath(roundedRect: bar, cornerRadius: bar.height / 2).cgPath)
            c.fillPath()
            c.setFillColor(UIColor(white: 1, alpha: 0.6).cgColor)              // lit top edge
            c.addPath(UIBezierPath(roundedRect: bar.insetBy(dx: bar.height * 0.4, dy: 0).offsetBy(dx: 0, dy: -bar.height * 0.18)
                                    .divided(atDistance: bar.height * 0.35, from: .minYEdge).slice, cornerRadius: bar.height * 0.2).cgPath)
            c.fillPath()
        }
        cache[key] = i
        return i
    }

    /// Dye-sublimated legend: the ink sits in the plastic, so it is faintly grainy and
    /// soft-edged rather than a flat print. Once per legend (legends are cached): two
    /// draws and a tiled grain mask, no per-pixel work.
    static func dyeSublimated(_ img: UIImage) -> UIImage {
        guard MechanicalDetail.enabled.contains(.legendInk), let cg = img.cgImage else { return img }
        let w = cg.width, h = cg.height
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        // a faint bleed under the ink, then the ink itself, then the grain
        ctx.setAlpha(0.22)
        ctx.draw(cg, in: rect.offsetBy(dx: 0.6, dy: -0.4))
        ctx.setAlpha(1)
        ctx.draw(cg, in: rect)
        ctx.setBlendMode(.destinationIn)
        ctx.draw(grain, in: CGRect(x: 0, y: 0, width: grain.width, height: grain.height), byTiling: true)
        guard let out = ctx.makeImage() else { return img }
        return UIImage(cgImage: out, scale: img.scale, orientation: .up)
    }

    /// 64 px tile of alpha 0.8...1, deterministic.
    private static let grain: CGImage = {
        let n = 64
        var px = [UInt8](repeating: 0, count: n * n * 4)
        var rng = SplitMix(seed: 0xD1E5_0B)
        for i in 0..<(n * n) { px[i * 4 + 3] = UInt8(204 + rng.next() % 52) }
        let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }()
}

// MARK: - One key's rig

/// The moving parts under one Mechanical key. The cap, its legend and glint ride `mover`;
/// the housing, stabilisers and the cap's shadow stay put; the slider tabs ride their
/// slots; the click leaf flicks; the stabiliser wire's legs shorten as it rotates. Plain
/// layers with images or a fill colour (no views, no drawing, no backing stores), so a
/// press only sets transforms and adds a few prebuilt Core Animation keyframes.
final class MechanicalRig {
    static func applies(to renderer: KeyRenderer) -> Bool { renderer.theme == .mechanical }

    private unowned let host: UIView
    private let spec: KeySpec
    private let renderer: KeyRenderer
    private let cap: UIImageView, legend: UIImageView, glint: UIImageView
    /// Everything that rides the stem.
    private let mover = UIView()
    /// The cap's own slight rotation (each cap sits a hair differently).
    private let body = UIView()
    /// The switch, stabilisers, wire and the cap's shadow: under everything that moves.
    private let under = CALayer()
    private let shadow = CALayer()
    private var tabs: [CALayer] = []
    private let leaf = CALayer()
    private let bump = CALayer()
    /// Stabiliser wire: two legs (plain layers, scaled as they rotate) and the bar
    /// resting on the glass (a small shape layer, so it can flex).
    private var legs: [CALayer] = []
    private let bar = CAShapeLayer(), barShadow = CAShapeLayer()
    private var legRest: CGFloat = 0
    private var shadowUp: CGImage?, shadowDown: CGImage?
    private var origin: CGPoint = .zero
    private var unit: CGFloat = 1
    private var faceHalfW: CGFloat = 0
    private var stabX: CGFloat = 0
    var seed = 0

    private var detail: MechanicalDetail { MechanicalDetail.enabled }
    private var isStabilized: Bool {
        spec.width >= 2 || spec.width > 1.05 && [KeyKind.space, .ret, .shift, .delete].contains(spec.kind)
    }
    private var isHoming: Bool { spec.kind == .char("f") || spec.kind == .char("j") }

    init(host: UIView, spec: KeySpec, renderer: KeyRenderer, cap: UIImageView, legend: UIImageView, glint: UIImageView) {
        self.host = host
        self.spec = spec
        self.renderer = renderer
        self.cap = cap
        self.legend = legend
        self.glint = glint
        for v in [mover, body] { v.isUserInteractionEnabled = false }
        host.insertSubview(mover, at: 0)
        host.layer.insertSublayer(under, below: mover.layer)
        mover.addSubview(body)
        body.addSubview(cap)
        body.addSubview(legend)
        body.addSubview(glint)
        body.layer.insertSublayer(bump, below: glint.layer)
        cap.layer.allowsEdgeAntialiasing = true
        barShadow.strokeColor = UIColor(white: 0, alpha: 0.22).cgColor
        bar.strokeColor = UIColor(white: 0.52, alpha: 1).cgColor
        for l in [barShadow, bar] {
            l.fillColor = nil
            l.lineCap = .round
        }
    }

    /// Back to a plain key (theme change).
    func uninstall() {
        for v in [cap, legend, glint] { host.addSubview(v) }
        cap.transform = .identity
        legend.transform = .identity
        under.removeFromSuperlayer()
        bump.removeFromSuperlayer()
        mover.removeFromSuperview()
    }

    // MARK: layout

    /// `capImage`: the cap as rendered (the rig ages it per key).
    /// `faceOrigin`: the face's top-left inside the key view (the renderer's insets).
    func layout(face: CGRect, faceOrigin o: CGPoint, unit: CGFloat, screenScale s: CGFloat, capImage: UIImage?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        self.unit = unit
        let b = host.bounds
        origin = CGPoint(x: o.x + face.width / 2, y: o.y + face.height / 2)
        faceHalfW = face.width / 2
        under.frame = b
        mover.bounds = b
        mover.center = CGPoint(x: b.midX, y: b.midY)
        body.bounds = b
        body.center = CGPoint(x: b.midX, y: b.midY)
        let parts = MechanicalParts.shared
        func img(_ n: String, stretch: Bool = false) -> UIImage? {
            parts.image(n, unit: unit, scale: s, renderer: renderer, stretch: stretch)
        }
        /// A layer showing `image` centred `dx` right of the key's origin.
        func sprite(_ l: CALayer, _ image: UIImage?, dx: CGFloat = 0, in parent: CALayer) {
            l.contents = image?.cgImage
            l.contentsScale = image?.scale ?? s
            l.bounds = CGRect(origin: .zero, size: image?.size ?? .zero)
            l.position = parent.convert(CGPoint(x: origin.x + dx, y: origin.y), from: under)
            parent.addSublayer(l)
        }

        // cap: a little aged, a hair rotated, each its own
        let character = detail.contains(.capCharacter)
        var rng = SplitMix(seed: UInt64(bitPattern: Int64(seed &* 2654435761 &+ 97)))
        let variant = Int(rng.next() % 4)
        if let capImage {
            cap.image = character && renderer.capAsset(for: spec) == "key_sq_cream"
                ? parts.agedCap(capImage, variant: variant) : capImage
        }
        let spin = character ? (CGFloat(rng.unit()) - 0.5) * 2 * 0.0045 : 0
        let nudge = character ? (CGFloat(rng.unit()) - 0.5) * 0.3 : 0
        body.transform = CGAffineTransform(translationX: nudge, y: 0).rotated(by: spin * (spec.width > 1.05 ? 0.3 : 1))
        // the legend is printed on the cap's top surface, so it is foreshortened like it
        legend.transform = CGAffineTransform(scaleX: 1, y: MechGeo.cosT / cos(16 * .pi / 180))
        bump.isHidden = !(character && isHoming)
        if !bump.isHidden {
            let bi = parts.homingBump(unit: unit, scale: s)
            bump.contents = bi.cgImage
            bump.contentsScale = bi.scale
            bump.bounds = CGRect(origin: .zero, size: bi.size)
            bump.position = CGPoint(x: origin.x, y: origin.y - MechGeo.homingV * unit)
        }

        // the cap's shadow on the switch and the glass, tighter when pressed; stretched
        // through its centre column like the cap
        // wide caps stretch their shadow through the centre column, which would smear the
        // 1u switch's shading across bare glass: they cast the ground-only shadow instead
        let shade = detail.contains(.switches) && spec.width <= 1.05 ? "mk_capshadow" : "mk_capshadow_float"
        let su = img("\(shade)_up")
        shadowUp = su?.cgImage
        shadowDown = detail.contains(.motion) ? img("\(shade)_down")?.cgImage : shadowUp
        under.sublayers?.forEach { $0.removeFromSuperlayer() }
        tabs = []; legs = []
        if let su {
            let w = su.size.width
            shadow.contents = shadowUp
            shadow.contentsScale = su.scale
            shadow.contentsCenter = CGRect(x: (w / 2 - 0.5 / su.scale) / w, y: 0, width: 1 / su.scale / w, height: 1)
            shadow.frame = b
        }

        // switches
        stabX = isStabilized ? max(0, faceHalfW - MechGeo.stabInset * unit) : 0
        let stabs = detail.contains(.stabilizers) && stabX > 0
        if detail.contains(.switches) {
            var mounts: [(x: CGFloat, stab: Bool)] = [(0, false)]
            if stabs { mounts += [(-stabX, true), (stabX, true)] }
            for (x, stab) in mounts {
                sprite(CALayer(), img(stab ? "mk_stab" : "mk_housing"), dx: x, in: under)
                // slot window: the tab is only seen through it
                let slot = CALayer()
                slot.masksToBounds = true
                let top = origin.y - MechGeo.slotTopV * unit
                let bottom = origin.y - MechGeo.slotBottomV * unit
                let hw = MechGeo.slotHalfW * unit
                slot.frame = CGRect(x: origin.x + x - hw, y: top, width: hw * 2, height: bottom - top)
                under.addSublayer(slot)
                let t = CALayer()
                sprite(t, img(stab ? "mk_stabtab" : "mk_tab"), dx: x, in: slot)
                tabs.append(t)
            }
            if let li = img("mk_leaf") {
                // pivot on the rivet
                let rootX = MechGeo.leafRoot.x * unit, rootY = MechGeo.leafRoot.y * unit
                leaf.transform = CATransform3DIdentity
                leaf.anchorPoint = CGPoint(x: 0.5 + rootX / li.size.width, y: 0.5 + rootY / li.size.height)
                sprite(leaf, li, in: under)
                leaf.position = CGPoint(x: origin.x + rootX, y: origin.y + rootY)
            }
            if stabs { layoutWire() }
        }
        under.addSublayer(shadow)
        buildAnims()
    }

    private func layoutWire() {
        let topY = origin.y - MechGeo.stabTabV * unit
        let barY = origin.y - MechGeo.wireBarV * unit
        legRest = barY - topY
        let w = unit * 0.075
        for x in [origin.x - stabX, origin.x + stabX] {
            // shadow, then the steel leg with a lit edge; anchored on the bar
            for (dx, dy, width, color) in [(unit * 0.04, unit * 0.07, unit * 0.11, UIColor(white: 0, alpha: 0.22)),
                                           (0, 0, w, UIColor(white: 0.52, alpha: 1))] {
                let leg = CALayer()
                leg.backgroundColor = color.cgColor
                leg.cornerRadius = width / 2
                leg.anchorPoint = CGPoint(x: 0.5, y: 1)
                leg.bounds = CGRect(x: 0, y: 0, width: width, height: legRest)
                leg.position = CGPoint(x: x + dx, y: barY + dy)
                if dx == 0 {
                    let shine = CALayer()
                    shine.backgroundColor = UIColor(white: 1, alpha: 0.75).cgColor
                    shine.frame = CGRect(x: w * 0.18, y: 0, width: w * 0.3, height: legRest)
                    leg.addSublayer(shine)
                }
                under.addSublayer(leg)
                legs.append(leg)
            }
        }
        // the bar: a tight frame (a shape layer's backing store is as big as its bounds)
        let f = CGRect(x: origin.x - stabX - unit * 0.1, y: barY - unit * 0.2, width: 2 * stabX + unit * 0.2, height: unit * 0.5)
        bar.frame = f
        barShadow.frame = f.offsetBy(dx: unit * 0.04, dy: unit * 0.07)
        bar.lineWidth = w
        barShadow.lineWidth = unit * 0.11
        setBar(barPath(bow: 0))
        under.addSublayer(barShadow)
        under.addSublayer(bar)
    }

    // MARK: press

    /// Press: the cap and tabs reach the bottom at once (any delay reads as lag), then
    /// squash and rebound a hair; off-centre presses on wide keys tilt and level.
    /// Release: spring back past rest and settle.
    func setPressed(_ pressed: Bool, touchX: CGFloat?) {
        let d = detail
        let travel = MechGeo.travelV * unit
        let movers = [mover.layer] + tabs
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        movers.forEach { $0.removeAnimation(forKey: "travel"); $0.removeAnimation(forKey: "tilt") }
        let t = pressed ? CATransform3DMakeTranslation(0, travel, 0) : CATransform3DIdentity
        movers.forEach { $0.transform = t }
        shadow.contents = pressed ? shadowDown : shadowUp
        // wire legs: shorter on screen as the wire rotates down with the stabilisers
        let legScale = pressed ? CATransform3DMakeScale(1, (legRest - travel) / legRest, 1) : CATransform3DIdentity
        for l in legs { l.removeAllAnimations(); l.transform = legScale }
        CATransaction.commit()

        // the travel curve (built at layout), as offsets from the model position
        let travelAnim = pressed ? anims.press : anims.release
        if let travelAnim { movers.forEach { $0.add(travelAnim, forKey: "travel") } }

        // off-centre press on a stabilised key: that end goes first, the wire levels it
        var tilt: [CGFloat] = [0, 0, 0, 0]
        if pressed, d.contains(.stabilizers), stabX > 0, let touchX, faceHalfW > 0 {
            let frac = max(-1, min(1, (touchX - origin.x) / faceHalfW))
            let angle = frac * travel * 0.75 / faceHalfW
            tilt = [angle, angle * 0.35, -angle * 0.08, 0]
            let r = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            r.values = tilt
            r.keyTimes = [0, 0.4, 0.75, 1]
            r.duration = 0.1
            r.isAdditive = true
            mover.layer.add(r, forKey: "tilt")
            for (i, tab) in tabs.enumerated() where i > 0 {
                let side: CGFloat = i == 1 ? -1 : 1
                let s = CAKeyframeAnimation(keyPath: "transform.translation.y")
                s.values = tilt.map { side * stabX * $0 }
                s.keyTimes = r.keyTimes
                s.duration = r.duration
                s.isAdditive = true
                tab.add(s, forKey: "tilt")
            }
        }

        // the wire follows its stabiliser tabs: legs rotate (shorten), the bar flexes
        if !legs.isEmpty, d.contains(.motion) || tilt[0] != 0 {
            let curve = (travelAnim?.values as? [CGFloat]).map { c in pressed ? c.map { $0 + travel } : c }
                ?? [pressed ? travel : 0, pressed ? travel : 0, pressed ? travel : 0, pressed ? travel : 0]
            for (i, leg) in legs.enumerated() {
                let side: CGFloat = i < 2 ? -1 : 1
                let a = CAKeyframeAnimation(keyPath: "transform.scale.y")
                a.values = (0..<4).map { (legRest - curve[$0] - side * stabX * tilt[$0]) / legRest }
                a.keyTimes = [0, 0.4, 0.75, 1]
                a.duration = 0.11
                leg.add(a, forKey: "rotate")
            }
            if d.contains(.motion) {
                bar.add(pressed ? anims.barPress : anims.barRelease, forKey: "flex")
                barShadow.add(pressed ? anims.barPress : anims.barRelease, forKey: "flex")
            }
        }

        // click leaf: tripped by the tab on the way down, a softer tick on the way up
        if leaf.superlayer != nil {
            leaf.add(pressed ? anims.leafPress : anims.leafRelease, forKey: "flick")
        }
    }

    /// Press-path animations, built once per layout (Core Animation copies on add).
    private struct Anims {
        var press: CAKeyframeAnimation?
        var release: CAKeyframeAnimation?
        var leafPress = CAKeyframeAnimation(), leafRelease = CAKeyframeAnimation()
        var barPress = CAKeyframeAnimation(), barRelease = CAKeyframeAnimation()
    }
    private var anims = Anims()

    private func buildAnims() {
        let motion = detail.contains(.motion)
        let travel = MechGeo.travelV * unit
        func key(_ path: String, _ values: [Any], _ times: [NSNumber], _ duration: CFTimeInterval, additive: Bool) -> CAKeyframeAnimation {
            let a = CAKeyframeAnimation(keyPath: path)
            a.values = values
            a.keyTimes = times
            a.duration = duration
            a.isAdditive = additive
            return a
        }
        // press: already at the bottom; squash a hair further and rebound
        anims.press = motion ? key("transform.translation.y", [0, unit * 0.05, -unit * 0.018, 0] as [CGFloat], [0, 0.3, 0.65, 1], 0.075, additive: true) : nil
        // release: spring back past rest and settle
        let release = motion
            ? key("transform.translation.y", [travel, -unit * 0.07, unit * 0.02, 0] as [CGFloat], [0, 0.45, 0.78, 1], 0.12, additive: false)
            : key("transform.translation.y", [travel, travel * 0.3, 0, 0] as [CGFloat], [0, 0.5, 1, 1], 0.07, additive: false)
        release.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        anims.release = release
        anims.leafPress = key("transform.rotation.z", [0, 0.24, -0.08, 0.025, 0] as [CGFloat], [0, 0.22, 0.5, 0.78, 1], 0.15, additive: false)
        anims.leafRelease = key("transform.rotation.z", [0, 0.1, -0.03, 0] as [CGFloat], [0, 0.35, 0.7, 1], 0.1, additive: false)
        if !legs.isEmpty {
            let flat = barPath(bow: 0)
            anims.barPress = key("path", [flat, barPath(bow: unit * 0.05), barPath(bow: -unit * 0.015), flat], [0, 0.3, 0.7, 1], 0.1, additive: false)
            anims.barRelease = key("path", [flat, barPath(bow: -unit * 0.035), flat], [0, 0.4, 1], 0.1, additive: false)
        }
    }

    /// The plate flexing under a neighbour's press: the whole switch dips a fraction.
    func flex(_ points: CGFloat) {
        let bucket = Int((points * 20).rounded())          // 0.05 pt steps
        guard bucket > 0 else { return }
        let a: CAKeyframeAnimation
        if let cached = Self.flexAnims[bucket] { a = cached } else {
            let p = CGFloat(bucket) / 20
            a = CAKeyframeAnimation(keyPath: "transform.translation.y")
            a.values = [0, p, -p * 0.25, 0]
            a.keyTimes = [0, 0.3, 0.7, 1]
            a.duration = 0.11
            a.isAdditive = true
            Self.flexAnims[bucket] = a
        }
        host.layer.add(a, forKey: "flex")
    }
    private static var flexAnims: [Int: CAKeyframeAnimation] = [:]

    // MARK: wire

    private func setBar(_ p: CGPath) {
        bar.path = p
        barShadow.path = p
    }

    /// The wire's bar, between the legs, resting on the glass (layer-local).
    private func barPath(bow: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let y = unit * 0.2, l = unit * 0.1, r = l + 2 * stabX
        p.move(to: CGPoint(x: l, y: y))
        p.addQuadCurve(to: CGPoint(x: r, y: y), control: CGPoint(x: (l + r) / 2, y: y + bow * 2))
        return p
    }
}

/// Small deterministic generator, so each cap's character is the same every launch.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}

// MARK: - Case rail

/// The keyboard case's top rail: badge, screws, seam and lock lights. Sits above the top
/// row; an object on the glass, never a background.
final class MechanicalCase: UIView {
    private let rail = UIImageView(), badge = UIImageView(), leds = UIImageView(), ledOn = UIImageView()
    private let screws = [UIImageView(), UIImageView()]
    private let glow = CAGradientLayer()
    private(set) var capsLock = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        for v in [rail, badge, leds, ledOn] + screws { addSubview(v) }
        glow.type = .radial
        glow.colors = [UIColor(red: 0.4, green: 1, blue: 0.35, alpha: 0.55).cgColor,
                       UIColor(red: 0.3, green: 1, blue: 0.3, alpha: 0).cgColor]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(glow)
        ledOn.alpha = 0
        glow.opacity = 0
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Lays the rail out across `width` with its body's top edge at `top`.
    func layout(width: CGFloat, top: CGFloat, inset: CGFloat, unit: CGFloat, scale: CGFloat, renderer: KeyRenderer) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let parts = MechanicalParts.shared
        func img(_ n: String, stretch: Bool = false) -> UIImage? {
            parts.image(n, unit: unit, scale: scale, renderer: renderer, stretch: stretch)
        }
        let originY = top            // the rail body's top-back edge sits at its origin
        let left = inset, right = width - inset
        if let r = img("mk_rail", stretch: true) {
            rail.image = r
            let m = MechGeo.railMargin * unit
            rail.frame = CGRect(x: left - m, y: originY - r.size.height / 2, width: right - left + 2 * m, height: r.size.height)
        }
        func put(_ v: UIImageView, _ name: String, x: CGFloat) {
            v.image = img(name)
            v.bounds = CGRect(origin: .zero, size: v.image?.size ?? .zero)
            v.center = CGPoint(x: x, y: originY)
        }
        put(badge, "mk_badge", x: left + 1.5 * unit)
        let ledX = right - 1.5 * unit
        put(leds, "mk_leds", x: ledX)
        put(ledOn, "mk_ledon", x: ledX)
        put(screws[0], "mk_screw", x: left + 0.3 * unit)
        put(screws[1], "mk_screw", x: right - 0.3 * unit)
        let g = unit * 0.9
        glow.frame = CGRect(x: ledX - g / 2, y: originY - MechGeo.railLEDV * unit - g / 2, width: g, height: g)
    }

    func setCapsLock(_ on: Bool) {
        guard on != capsLock else { return }
        capsLock = on
        UIView.animate(withDuration: on ? 0.05 : 0.18) { self.ledOn.alpha = on ? 1 : 0 }
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = glow.presentation()?.opacity ?? glow.opacity
        a.toValue = on ? 1 : 0
        a.duration = on ? 0.05 : 0.18
        glow.opacity = on ? 1 : 0
        glow.add(a, forKey: "opacity")
    }
}

// MARK: - Dust

enum MechanicalDust {
    /// Specks and a few lint fibres on the glass, mostly in the gaps between switches
    /// where dust collects. Deterministic: the same dust every time.
    static func draw(in ctx: CGContext, bounds: CGRect, faces: [CGRect], unit: CGFloat, dark: Bool) {
        guard MechanicalDetail.enabled.contains(.dust), !faces.isEmpty else { return }
        var rng = SplitMix(seed: 0xC1AC_D057)
        let tone: CGFloat = dark ? 0.62 : 0.42
        // gaps: below each cap, beside its housing, where the glass shows
        for f in faces {
            let n = 1 + Int(rng.next() % 3)
            for _ in 0..<n {
                let x = f.minX + CGFloat(rng.unit()) * f.width
                let y = f.maxY + unit * (0.15 + 0.6 * CGFloat(rng.unit()))
                let r = unit * (0.02 + 0.035 * CGFloat(rng.unit()))
                ctx.setFillColor(UIColor(white: tone, alpha: 0.18 + 0.22 * CGFloat(rng.unit())).cgColor)
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2 * (0.6 + 0.4 * CGFloat(rng.unit()))))
            }
        }
        // a few lint fibres
        ctx.setLineCap(.round)
        for _ in 0..<5 {
            let f = faces[Int(rng.next() % UInt64(faces.count))]
            let x = f.minX + CGFloat(rng.unit()) * f.width
            let y = f.maxY + unit * (0.3 + 0.5 * CGFloat(rng.unit()))
            let len = unit * (0.35 + 0.5 * CGFloat(rng.unit()))
            let a = CGFloat(rng.unit()) * .pi
            ctx.setStrokeColor(UIColor(white: tone, alpha: 0.22).cgColor)
            ctx.setLineWidth(unit * 0.018)
            ctx.move(to: CGPoint(x: x, y: y))
            ctx.addQuadCurve(to: CGPoint(x: x + cos(a) * len, y: y + sin(a) * len * 0.4),
                             control: CGPoint(x: x + cos(a + 0.8) * len * 0.6, y: y + sin(a + 0.8) * len * 0.5))
            ctx.strokePath()
        }
    }
}
