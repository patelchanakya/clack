import UIKit

// MARK: - Rig contract

/// Moving machinery a theme puts between the system glass and its keys. `KeyboardView`
/// owns at most one and calls it from layout and the touch path. A rig works only with
/// pre-rendered images, transforms and Core Animation: the touch path adds animations
/// and never draws, decodes or allocates images.
protocol KeyboardRig: UIView {
    /// Rebuild for a new size. `pages` holds every page's keys, already laid out.
    func layout(_ g: RigGeometry, pages: [(rows: [[KeySpec]], keys: [KeyView])], visible: [KeyView])
    func show(keys: [KeyView])
    /// `p` is the touch in the key's own coordinates.
    func press(_ key: KeyView, at p: CGPoint)
    func release(_ key: KeyView)
    func setDark(_ dark: Bool)
    func setShift(_ state: RigShift)
    func setCarriage(column: Int)
    func ringBell()
    /// Undo everything done to the keys and leave the view.
    func tearDown()
    /// The rig draws its own typebars and key levers (the view's plain ones are hidden).
    var drawsTypebars: Bool { get }
}

enum RigShift { case off, once, locked }

struct RigGeometry {
    let bounds: CGRect
    let firstRowY: CGFloat
    let pitch: CGFloat
    /// key face height
    let d: CGFloat
    let screenScale: CGFloat
}

// MARK: - Detail switches

/// Every typewriter detail, each switchable on its own. To strip the board back, remove
/// options from `TypewriterRig.details` (e.g. `.all.subtracting([.dust, .keyTilt])`).
public struct TypewriterDetails: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// Key levers: wire from each key back to its typebar, dipping with the key.
    public static let levers = TypewriterDetails(rawValue: 1 << 0)
    /// Bellcrank at the back of each lever, rocking on its rivet.
    public static let bellcranks = TypewriterDetails(rawValue: 1 << 1)
    /// Return spring under each key, compressing on the stroke.
    public static let springs = TypewriterDetails(rawValue: 1 << 2)
    /// Collar on each lever where it clears the row in front, riding down with the key.
    public static let collars = TypewriterDetails(rawValue: 1 << 3)
    /// One typebar per key in a fan, swinging up to the printing point.
    public static let typebars = TypewriterDetails(rawValue: 1 << 4)
    /// Slotted segment under the bar heels and the felt rest under the heads.
    public static let segment = TypewriterDetails(rawValue: 1 << 5)
    /// Shift lifts the whole basket (segment and bars).
    public static let basketShift = TypewriterDetails(rawValue: 1 << 6)
    /// Space bar rides on two hooked brackets that drop and rock with it.
    public static let spaceBrackets = TypewriterDetails(rawValue: 1 << 7)
    /// Shift, delete and return have their own levers and cranks at the board's edges.
    public static let functionLevers = TypewriterDetails(rawValue: 1 << 8)
    /// Carriage scale that steps left a column per character, with margin stops.
    public static let carriage = TypewriterDetails(rawValue: 1 << 9)
    /// Escapement wheel that ticks a tooth per character.
    public static let escapement = TypewriterDetails(rawValue: 1 << 10)
    /// Margin bell that visibly rings at column 60.
    public static let bell = TypewriterDetails(rawValue: 1 << 11)
    /// Ribbon, type guide, and the ribbon vibrator that pops up on each strike.
    public static let ribbon = TypewriterDetails(rawValue: 1 << 12)
    /// Carriage-return lever and line-space ratchet that move on return.
    public static let returnLever = TypewriterDetails(rawValue: 1 << 13)
    /// Screws holding the plate.
    public static let plateHardware = TypewriterDetails(rawValue: 1 << 14)
    /// Keys tip toward where the finger lands.
    public static let keyTilt = TypewriterDetails(rawValue: 1 << 15)
    /// Highlight on the chrome rim that slides round as the key goes down.
    public static let rimGlint = TypewriterDetails(rawValue: 1 << 16)
    /// Each key sits a little differently (turn, offset, rim brightness).
    public static let keyVariation = TypewriterDetails(rawValue: 1 << 17)
    /// Dust specks and fine wear on the glass tops.
    public static let dust = TypewriterDetails(rawValue: 1 << 18)
    /// Tight contact shadow under each key that pulls in on press.
    public static let contactShadow = TypewriterDetails(rawValue: 1 << 19)
    /// Key springs back past its rest and settles on release.
    public static let releaseBounce = TypewriterDetails(rawValue: 1 << 20)

    public static let all = TypewriterDetails(rawValue: (1 << 21) - 1)
}

// MARK: - Typewriter rig

final class TypewriterRig: UIView, KeyboardRig {
    /// The switches. Change here to strip details back.
    static var details: TypewriterDetails = .all
    private var on: TypewriterDetails { Self.details }

    var drawsTypebars: Bool { on.contains(.typebars) || on.contains(.levers) }

    private let renderer: KeyRenderer
    init(renderer: KeyRenderer) {
        self.renderer = renderer
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
    }
    required init?(coder: NSCoder) { fatalError() }

    // geometry
    private var g = RigGeometry(bounds: .zero, firstRowY: 0, pitch: 0, d: 0, screenScale: 3)
    private var unitPt: CGFloat { g.d / 2 }          // one Blender unit on screen
    private var dark = false
    private var lift: CGFloat { dark ? renderer.palette(dark: true).barLift : 0 }

    // layers
    private let plateLayer = CALayer()      // screws, static
    private let carriageClip = CALayer()
    private let scaleLayer = CALayer()
    private let pointer = CALayer()
    private let basket = CALayer()          // segment, felt, bars: moves on shift
    private let basketStatic = CALayer()
    private var bars: [CALayer] = []
    private var barHeel: [CGPoint] = []
    private let ribbonLayer = CALayer()
    private let guideLayer = CALayer()
    private let vibrator = CALayer()
    private let escapeWheel = CALayer()
    private let crLever = CALayer()
    private let lineRatchet = CALayer()
    private let bellLayer = CALayer()
    private let hammer = CALayer()
    private var bellWaves: [CALayer] = []
    private var pageLayers: [CALayer] = []

    private struct Linkage {
        var wire: CALayer?, wireRest = CATransform3DIdentity, wirePressed = CATransform3DIdentity
        var collar: CALayer?
        var crank: CALayer?, crankTurn: CGFloat = 0
        var spring: CALayer?
        var shadow: CALayer?
        var glint: CALayer?
        var bar: Int?
        var brackets: [CALayer] = []
        var rest = CATransform3DIdentity      // key's resting sublayer transform
    }
    private var links: [ObjectIdentifier: Linkage] = [:]

    private var column = 0
    private var escapeAngle: CGFloat = 0
    private var ratchetAngle: CGFloat = 0
    private var shift: RigShift = .off
    private let colW: CGFloat = 3.6
    private let scaleCols = (-12, 92)

    // MARK: images

    private static let partNames = ["lever", "clevis", "spring", "crank", "slot", "screw", "rivet", "bell", "hammer",
                                    "bracket", "vibrator", "ribbon", "guide", "crlever", "ratchet", "stop"]
    private static let sources: [String: CGImage] = {
        var s: [String: CGImage] = [:]
        for n in partNames {
            guard let url = Bundle.clackKit.url(forResource: "tw_\(n)", withExtension: "png"),
                  let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let img = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
            else { continue }
            s[n] = img
        }
        return s
    }()
    private var imageCache: [String: CGImage] = [:]

    /// Parts the bundle is missing (tests keep this empty).
    static var missingParts: [String] { partNames.filter { sources[$0] == nil } }

    /// The typebar a key drives, if it has one.
    func bar(for key: KeyView) -> Int? { links[ObjectIdentifier(key)]?.bar }

    /// A part resampled to its on-screen pixels (`scale` shrinks or grows it from its
    /// render size), lightened on dark glass like the typebars.
    private func part(_ name: String, scale k: CGFloat = 1) -> (img: CGImage, size: CGSize)? {
        guard let src = Self.sources[name] else { return nil }
        let pxPerUnit = unitPt * g.screenScale * k
        let w = max(1, Int((CGFloat(src.width) / renderer.ppu * pxPerUnit).rounded()))
        let h = max(1, Int((CGFloat(src.height) / renderer.ppu * pxPerUnit).rounded()))
        let size = CGSize(width: CGFloat(w) / g.screenScale, height: CGFloat(h) / g.screenScale)
        let key = "\(name)-\(w)x\(h)-\(lift)"
        if let c = imageCache[key] { return (c, size) }
        guard let ctx = Self.context(w, h) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))
        if lift > 0 {
            ctx.setBlendMode(.sourceAtop)
            ctx.setFillColor(UIColor(white: 1, alpha: lift).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }
        guard let img = ctx.makeImage() else { return nil }
        imageCache[key] = img
        return (img, size)
    }

    private static func context(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// Draw in points with UIKit orientation into an image of `size` points.
    private func drawn(_ size: CGSize, _ body: (CGContext) -> Void) -> CGImage? {
        let s = g.screenScale
        guard size.width > 0, size.height > 0,
              let ctx = Self.context(Int((size.width * s).rounded(.up)), Int((size.height * s).rounded(.up))) else { return nil }
        ctx.translateBy(x: 0, y: size.height * s)
        ctx.scaleBy(x: s, y: -s)
        UIGraphicsPushContext(ctx)
        body(ctx)
        UIGraphicsPopContext()
        return ctx.makeImage()
    }

    private func spriteLayer(_ name: String, scale k: CGFloat = 1, center: CGPoint, anchor: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> CALayer {
        let l = CALayer()
        if let p = part(name, scale: k) {
            l.contents = p.img
            l.contentsScale = g.screenScale
            l.bounds = CGRect(origin: .zero, size: p.size)
        }
        l.anchorPoint = anchor
        l.position = center
        return l
    }

    // MARK: layout

    func layout(_ geo: RigGeometry, pages: [(rows: [[KeySpec]], keys: [KeyView])], visible: [KeyView]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        g = geo
        frame = geo.bounds
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        for (_, l) in links { l.glint?.removeFromSuperlayer() }
        links = [:]
        pageLayers = []
        bars = []
        imageCache = [:]
        let W = geo.bounds.width, H = geo.bounds.height, d = geo.d

        // --- fan geometry: one bar per letter key
        let n = 26
        barHeel = (0..<n).map { i in
            let t = (CGFloat(i) + 0.5) / CGFloat(n)
            let arc = pow((t - 0.5) * 2, 2) * d * 0.22
            return CGPoint(x: W * 0.085 + W * 0.83 * t, y: geo.firstRowY - d / 2 - 2 + arc)
        }
        let headTop: CGFloat = 19

        // --- plate hardware
        layer.addSublayer(plateLayer)
        plateLayer.frame = bounds
        plateLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        if on.contains(.plateHardware) {
            for p in [CGPoint(x: 7, y: geo.firstRowY - d * 0.5 - 6), CGPoint(x: W - 7, y: geo.firstRowY - d * 0.5 - 6),
                      CGPoint(x: 9, y: H - 4.5), CGPoint(x: W - 9, y: H - 4.5)] {
                let s = spriteLayer("screw", scale: 0.95, center: p)
                s.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat((p.x * 7 + p.y * 3).truncatingRemainder(dividingBy: 3))))
                plateLayer.addSublayer(s)
            }
        }

        // --- carriage scale across the top, moving under a fixed pointer
        if on.contains(.carriage) { buildCarriage(W: W) }

        // --- return lever and line-space ratchet, top left
        if on.contains(.returnLever) {
            let lv = spriteLayer("crlever", scale: 1.0, center: CGPoint(x: 9, y: 12), anchor: CGPoint(x: 0.11, y: 0.5))
            crLever.contents = lv.contents; crLever.contentsScale = lv.contentsScale
            crLever.bounds = lv.bounds; crLever.anchorPoint = lv.anchorPoint; crLever.position = lv.position
            crLever.transform = CATransform3DMakeRotation(-0.08, 0, 0, 1)
            let r = spriteLayer("ratchet", scale: 0.85, center: CGPoint(x: 11, y: 29))
            copy(r, to: lineRatchet)
            lineRatchet.transform = CATransform3DMakeRotation(ratchetAngle, 0, 0, 1)
            layer.addSublayer(lineRatchet)
            layer.addSublayer(crLever)
        }

        // --- the bell, top right
        if on.contains(.bell) {
            let b = spriteLayer("bell", scale: 0.86, center: CGPoint(x: W - 15, y: 15))
            copy(b, to: bellLayer)
            layer.addSublayer(bellLayer)
            bellWaves = (0..<2).map { _ in
                let w = CALayer()
                w.contents = drawn(CGSize(width: 30, height: 30)) { ctx in
                    ctx.setStrokeColor(UIColor(white: dark ? 1 : 0.2, alpha: 0.55).cgColor)
                    ctx.setLineWidth(0.7)
                    ctx.strokeEllipse(in: CGRect(x: 1, y: 1, width: 28, height: 28))
                }
                w.contentsScale = g.screenScale
                w.bounds = CGRect(x: 0, y: 0, width: 30, height: 30)
                w.position = bellLayer.position
                w.opacity = 0
                layer.addSublayer(w)
                return w
            }
            let hm = spriteLayer("hammer", scale: 0.9, center: CGPoint(x: W - 31, y: 25), anchor: CGPoint(x: 0.5, y: 0.92))
            copy(hm, to: hammer)
            hammer.transform = CATransform3DMakeRotation(0.55, 0, 0, 1)
            layer.addSublayer(hammer)
        }

        // --- ribbon, vibrator and type guide at the printing point
        if on.contains(.ribbon) {
            let cx = W / 2
            let v = spriteLayer("vibrator", scale: 0.72, center: CGPoint(x: cx, y: 17))
            copy(v, to: vibrator)
            layer.addSublayer(vibrator)
            if let rb = part("ribbon", scale: 0.75) {
                ribbonLayer.contents = rb.img
                ribbonLayer.contentsScale = g.screenScale
                ribbonLayer.contentsCenter = CGRect(x: 0.45, y: 0, width: 0.1, height: 1)
                ribbonLayer.bounds = CGRect(x: 0, y: 0, width: 70, height: rb.size.height)
                ribbonLayer.position = CGPoint(x: cx, y: 13)
                layer.addSublayer(ribbonLayer)
            }
            let gd = spriteLayer("guide", scale: 0.6, center: CGPoint(x: cx, y: 13.5))
            copy(gd, to: guideLayer)
            layer.addSublayer(guideLayer)
        }
        if on.contains(.escapement) {
            let e = spriteLayer("ratchet", scale: 0.7, center: CGPoint(x: W / 2 + 52, y: 15))
            copy(e, to: escapeWheel)
            escapeWheel.transform = CATransform3DMakeRotation(escapeAngle, 0, 0, 1)
            layer.addSublayer(escapeWheel)
        }

        // --- basket: segment slots, felt rest, bars
        layer.addSublayer(basket)
        basket.frame = bounds
        basket.sublayers?.forEach { $0.removeFromSuperlayer() }
        basket.transform = CATransform3DMakeTranslation(0, shiftOffset(shift), 0)
        if on.contains(.segment) {
            basketStatic.frame = bounds
            basketStatic.contentsScale = g.screenScale
            basketStatic.contents = drawn(bounds.size) { ctx in
                // felt rest under the type heads
                let felt = UIBezierPath()
                for (i, h) in barHeel.enumerated() {
                    let p = CGPoint(x: h.x, y: headTop + (h.y - barHeel[n / 2].y) + 9)
                    i == 0 ? felt.move(to: p) : felt.addLine(to: p)
                }
                ctx.setLineCap(.round)
                ctx.setLineWidth(3.2)
                ctx.setStrokeColor(UIColor(red: 0.17, green: 0.16, blue: 0.14, alpha: dark ? 0.9 : 0.62).cgColor)
                ctx.addPath(felt.cgPath); ctx.strokePath()
                ctx.setLineWidth(0.6)
                ctx.setStrokeColor(UIColor(white: 1, alpha: 0.12).cgColor)
                ctx.addPath(felt.cgPath); ctx.strokePath()
                // felt fibres
                var rng = SplitMix(seed: 7)
                for _ in 0..<260 {
                    let i = Int(rng.next() * Double(n - 1))
                    let a = barHeel[i], b = barHeel[i + 1]
                    let t = CGFloat(rng.next())
                    let y = headTop + (a.y + (b.y - a.y) * t - barHeel[n / 2].y) + 9 + CGFloat(rng.next() * 3.4 - 1.7)
                    ctx.setFillColor(UIColor(white: rng.next() < 0.5 ? 0 : 1, alpha: 0.12).cgColor)
                    ctx.fill(CGRect(x: a.x + (b.x - a.x) * t, y: y, width: 0.5, height: 0.5))
                }
                // segment blocks under the heels
                if let slot = part("slot", scale: 0.7) {
                    for (i, h) in barHeel.enumerated() {
                        let next = barHeel[min(n - 1, i + 1)], prev = barHeel[max(0, i - 1)]
                        let ang = atan2(next.y - prev.y, next.x - prev.x)
                        ctx.saveGState()
                        ctx.translateBy(x: h.x, y: h.y + 1)
                        ctx.rotate(by: ang)
                        ctx.scaleBy(x: 1, y: -1)
                        ctx.draw(slot.img, in: CGRect(x: -slot.size.width / 2, y: -slot.size.height / 2,
                                                       width: slot.size.width, height: slot.size.height))
                        ctx.restoreGState()
                    }
                }
                if let rv = part("rivet", scale: 1.1) {
                    for h in [barHeel[0], barHeel[n - 1]] {
                        ctx.saveGState(); ctx.translateBy(x: h.x + (h.x < W / 2 ? -9 : 9), y: h.y + 1); ctx.scaleBy(x: 1, y: -1)
                        ctx.draw(rv.img, in: CGRect(x: -rv.size.width / 2, y: -rv.size.height / 2, width: rv.size.width, height: rv.size.height))
                        ctx.restoreGState()
                    }
                }
            }
            basket.addSublayer(basketStatic)
        }
        if on.contains(.typebars) {
            let len = barHeel[n / 2].y - headTop
            let img = renderer.typebarImage(height: len, screenScale: g.screenScale, lift: lift)
            for h in barHeel {
                let b = CALayer()
                b.contents = img.cgImage
                b.contentsScale = img.scale
                b.bounds = CGRect(origin: .zero, size: img.size)
                b.anchorPoint = CGPoint(x: 0.5, y: 1)
                b.position = CGPoint(x: h.x, y: h.y + 2)
                basket.addSublayer(b)
                bars.append(b)
            }
        }

        // --- per-page linkage and per-key details
        for pg in pages {
            let pl = CALayer()
            pl.frame = bounds
            layer.insertSublayer(pl, below: basket)   // levers pass under the segment
            pageLayers.append(pl)
            build(page: pg, into: pl)
            pl.isHidden = !(pg.keys.first.map { k in visible.contains { $0 === k } } ?? false)
        }
        pageOwners = pages.compactMap { $0.keys.first }
    }

    /// Leave the keys as they were (theme switched away from the typewriter).
    func tearDown() {
        for (id, l) in links {
            l.glint?.removeFromSuperlayer()
            _ = id
        }
        links = [:]
        removeFromSuperview()
    }

    private func copy(_ from: CALayer, to l: CALayer) {
        l.contents = from.contents
        l.contentsScale = from.contentsScale
        l.bounds = from.bounds
        l.anchorPoint = from.anchorPoint
        l.position = from.position
        l.transform = CATransform3DIdentity
    }

    private func buildCarriage(W: CGFloat) {
        let clip = CGRect(x: 40, y: 1, width: W - 80, height: 8)
        carriageClip.frame = clip
        carriageClip.masksToBounds = true
        layer.addSublayer(carriageClip)
        let cols = scaleCols.1 - scaleCols.0
        let size = CGSize(width: CGFloat(cols) * colW, height: 8)
        let stop = part("stop", scale: 0.7)
        scaleLayer.contents = drawn(size) { ctx in
            // nickel rail
            let rail = CGRect(x: 0, y: 1.2, width: size.width, height: 5.6)
            let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [
                UIColor(white: dark ? 0.62 : 0.86, alpha: 1).cgColor, UIColor(white: dark ? 0.4 : 0.66, alpha: 1).cgColor,
                UIColor(white: dark ? 0.55 : 0.8, alpha: 1).cgColor] as CFArray, locations: [0, 0.6, 1])!
            ctx.saveGState(); ctx.clip(to: rail)
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: rail.minY), end: CGPoint(x: 0, y: rail.maxY), options: [])
            ctx.restoreGState()
            ctx.setStrokeColor(UIColor(white: 0, alpha: 0.35).cgColor)
            ctx.setLineWidth(0.4)
            ctx.stroke(rail)
            let ink = UIColor(white: 0.1, alpha: 0.9)
            let font = UIFont(name: "AmericanTypewriter", size: 3.4) ?? .systemFont(ofSize: 3.4)
            for c in scaleCols.0...scaleCols.1 {
                let x = CGFloat(c - scaleCols.0) * colW
                let major = c % 10 == 0, mid = c % 5 == 0
                ctx.setStrokeColor(ink.cgColor)
                ctx.setLineWidth(major ? 0.45 : 0.3)
                ctx.move(to: CGPoint(x: x, y: rail.minY))
                ctx.addLine(to: CGPoint(x: x, y: rail.minY + (major ? 2.4 : mid ? 1.7 : 1.0)))
                ctx.strokePath()
                if major, c >= 0 {
                    let s = NSAttributedString(string: "\(c)", attributes: [.font: font, .foregroundColor: ink])
                    s.draw(at: CGPoint(x: x + 0.5, y: rail.minY + 1.6))
                }
            }
            // margin stops at 0 and 65
            if let stop {
                for c in [0, 65] {
                    let x = CGFloat(c - scaleCols.0) * colW
                    ctx.saveGState(); ctx.translateBy(x: x, y: 4); ctx.scaleBy(x: 1, y: -1)
                    ctx.draw(stop.img, in: CGRect(x: -stop.size.width / 2, y: -stop.size.height / 2, width: stop.size.width, height: stop.size.height))
                    ctx.restoreGState()
                }
            }
        }
        scaleLayer.contentsScale = g.screenScale
        scaleLayer.bounds = CGRect(origin: .zero, size: size)
        scaleLayer.anchorPoint = .zero
        scaleLayer.position = CGPoint(x: carriageX(column), y: 0)
        carriageClip.addSublayer(scaleLayer)
        pointer.frame = CGRect(x: W / 2 - 0.6, y: 0, width: 1.2, height: 6)
        pointer.backgroundColor = UIColor(red: 0.72, green: 0.06, blue: 0.05, alpha: 1).cgColor
        pointer.cornerRadius = 0.6
        layer.addSublayer(pointer)
    }

    /// Carriage position for a column: the typed column sits under the pointer.
    private func carriageX(_ col: Int) -> CGFloat {
        let pointerInClip = bounds.width / 2 - carriageClip.frame.minX
        // the carriage locks a few columns past the right margin stop, like the real thing
        return pointerInClip - CGFloat(min(max(col, 0), 72) - scaleCols.0) * colW
    }

    private func build(page: (rows: [[KeySpec]], keys: [KeyView]), into pl: CALayer) {
        let W = g.bounds.width, d = g.d
        // letters in fan order: by x, then row
        var chars: [(k: KeyView, row: Int)] = []
        var idx = 0
        var rowOf: [ObjectIdentifier: Int] = [:]
        for (r, row) in page.rows.enumerated() {
            for spec in row {
                let k = page.keys[idx]; idx += 1
                rowOf[ObjectIdentifier(k)] = r
                if case .char = spec.kind { chars.append((k, r)) }
            }
        }
        let nb = barHeel.count
        let barOf = Self.assignBars(keys: chars.map { ($0.k.faceFrame.midX, $0.row) }, bars: barHeel.map(\.x))
            .enumerated().reduce(into: [ObjectIdentifier: Int]()) { $0[ObjectIdentifier(chars[$1.offset].k)] = $1.element }

        let shadowImg = contactShadowImage(d: d)
        for k in page.keys {
            let id = ObjectIdentifier(k)
            let f = k.faceFrame
            let row = rowOf[id] ?? 0
            var L = Linkage()
            var rng = SplitMix(seed: UInt64(abs(Int(f.midX * 31 + f.midY * 7))) &+ UInt64(row))

            // resting variation
            if on.contains(.keyVariation), k.spec.shape == .round {
                let rot = CGFloat(rng.next() * 2 - 1) * 0.022
                L.rest = CATransform3DTranslate(CATransform3DMakeRotation(rot, 0, 0, 1),
                                                CGFloat(rng.next() * 2 - 1) * 0.3, CGFloat(rng.next() * 2 - 1) * 0.25, 0)
            }
            k.layer.sublayerTransform = L.rest

            // contact shadow
            if on.contains(.contactShadow), let shadowImg {
                let s = CALayer()
                s.contents = shadowImg
                s.contentsScale = g.screenScale
                s.contentsCenter = CGRect(x: 0.45, y: 0, width: 0.1, height: 1)
                s.bounds = CGRect(x: 0, y: 0, width: f.width + d * 0.12, height: d * 1.12)
                s.position = CGPoint(x: f.midX + 0.6, y: f.midY + 1.4)
                s.opacity = 0.75
                pl.addSublayer(s)
                L.shadow = s
            }

            // glass-top overlay: rim glint and dust, inside the key so they move with it
            if k.spec.shape == .round, on.contains(.rimGlint) || on.contains(.dust) {
                let gl = CALayer()
                let m = k.bounds.width / 2 - f.width / 2
                gl.frame = CGRect(x: m, y: m, width: f.width, height: f.height)
                gl.contentsScale = g.screenScale
                gl.contents = glassOverlay(size: f.size, variant: Int(rng.next() * 4), angle: CGFloat(rng.next() * .pi * 2),
                                           rimAlpha: 0.75 + CGFloat(rng.next()) * 0.25)
                k.layer.addSublayer(gl)
                L.glint = gl
            }

            // levers
            var target: CGPoint?
            var crankAt: CGPoint?
            if let b = barOf[id] {
                L.bar = b
                target = CGPoint(x: barHeel[b].x, y: barHeel[b].y + 5)
                crankAt = CGPoint(x: barHeel[b].x, y: barHeel[b].y + 4.5)
            } else if on.contains(.functionLevers) {
                switch k.spec.kind {
                // straight back to a crank at the board's edge
                case .shift: target = CGPoint(x: f.minX + d * 0.42, y: barHeel[0].y + 10)
                case .delete: target = CGPoint(x: f.maxX - d * 0.42, y: barHeel[nb - 1].y + 10)
                default: break
                }
                crankAt = target
            }
            if let target, on.contains(.levers) {
                let from = CGPoint(x: k.spec.shape == .round ? f.midX : target.x,
                                   y: f.minY + d * 0.25)
                let (wire, rest, pressed) = makeWire(from: target, to: from, dip: pressDip)
                if let wire {
                    pl.addSublayer(wire)
                    L.wire = wire; L.wireRest = rest; L.wirePressed = pressed
                }
                // collar where the lever clears the row in front
                if on.contains(.collars), row > 0, k.spec.shape == .round {
                    let t = (f.minY - 4 - from.y) / (target.y - from.y)
                    let p = CGPoint(x: from.x + (target.x - from.x) * t, y: f.minY - 4)
                    let c = spriteLayer("clevis", scale: 0.55, center: p)
                    c.transform = CATransform3DMakeRotation(-atan2(target.x - from.x, from.y - target.y), 0, 0, 1)
                    pl.addSublayer(c)
                    L.collar = c
                }
            }
            if let crankAt, on.contains(.bellcranks), on.contains(.levers) || L.bar == nil {
                let c = spriteLayer("crank", scale: 0.62, center: crankAt)
                let mirror = crankAt.x > W / 2
                L.crankTurn = mirror ? -0.34 : 0.34
                var t = CATransform3DMakeRotation(CGFloat(rng.next() * 0.2 - 0.1), 0, 0, 1)
                if mirror { t = CATransform3DScale(t, -1, 1, 1) }
                c.transform = t
                pl.addSublayer(c)
                L.crank = c
            }
            // return spring under the key
            if on.contains(.springs), case .char = k.spec.kind {
                let s = spriteLayer("spring", scale: 0.68, center: .zero, anchor: CGPoint(x: 0.5, y: 1))
                s.position = CGPoint(x: f.midX + 0.4, y: f.maxY + 11.5)
                pl.insertSublayer(s, at: 0)
                L.spring = s
            }
            // space bar brackets
            if k.spec.kind == .space, on.contains(.spaceBrackets) {
                for (i, x) in [f.minX + f.width * 0.16, f.maxX - f.width * 0.16].enumerated() {
                    let b = spriteLayer("bracket", scale: 0.92, center: .zero, anchor: CGPoint(x: 0.5, y: 0.9))
                    b.position = CGPoint(x: x, y: g.bounds.height - 3.5)
                    if i == 1 { b.transform = CATransform3DMakeScale(-1, 1, 1) }
                    pl.addSublayer(b)
                    L.brackets.append(b)
                }
            }
            links[id] = L
        }
    }

    /// Give each key the free bar nearest above it, front row first, so every lever runs
    /// almost straight back and no two keys share a bar.
    static func assignBars(keys: [(x: CGFloat, row: Int)], bars: [CGFloat]) -> [Int] {
        var out = Array(repeating: 0, count: keys.count)
        var free = Set(bars.indices)
        for i in keys.indices.sorted(by: { (keys[$0].row, keys[$0].x) < (keys[$1].row, keys[$1].x) }) {
            guard let b = free.min(by: { (abs(bars[$0] - keys[i].x), $0) < (abs(bars[$1] - keys[i].x), $1) }) else { break }
            free.remove(b)
            out[i] = b
        }
        return out
    }

    /// A stretched wire from `a` (the back, fixed) to `b` (at the key), plus its pose with
    /// the key end dipped by `dip`.
    private func makeWire(from a: CGPoint, to b: CGPoint, dip: CGFloat) -> (CALayer?, CATransform3D, CATransform3D) {
        guard let w = part("lever", scale: 0.85) else { return (nil, CATransform3DIdentity, CATransform3DIdentity) }
        let l = CALayer()
        l.contents = w.img
        l.contentsScale = g.screenScale
        l.contentsCenter = CGRect(x: 0, y: 0.4, width: 1, height: 0.2)
        let len = hypot(b.x - a.x, b.y - a.y)
        l.bounds = CGRect(x: 0, y: 0, width: w.size.width, height: len)
        l.anchorPoint = CGPoint(x: 0.5, y: 0)
        l.position = a
        func pose(_ end: CGPoint) -> CATransform3D {
            let ang = -atan2(end.x - a.x, end.y - a.y)
            let s = hypot(end.x - a.x, end.y - a.y) / len
            return CATransform3DScale(CATransform3DMakeRotation(ang, 0, 0, 1), 1, s, 1)
        }
        let rest = pose(b)
        l.transform = rest
        return (l, rest, pose(CGPoint(x: b.x, y: b.y + dip)))
    }

    private func contactShadowImage(d: CGFloat) -> CGImage? {
        let size = CGSize(width: d * 1.12, height: d * 1.12)
        return drawn(size) { ctx in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [
                UIColor(white: 0, alpha: 0.32).cgColor, UIColor(white: 0, alpha: 0.18).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray,
                locations: [0.78, 0.88, 1])!
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: size.width / 2, options: [])
        }
    }

    private var overlayCache: [String: CGImage] = [:]
    /// Glass-top overlay for a round key: a bright arc on the chrome rim (top-left, where
    /// the window light falls) and a few specks of dust and hairline wear.
    private func glassOverlay(size: CGSize, variant: Int, angle: CGFloat, rimAlpha: CGFloat) -> CGImage? {
        let key = "\(Int(size.width * 10))-\(variant)-\(Int(angle * 100))-\(Int(rimAlpha * 100))-\(dark)"
        if let c = overlayCache[key] { return c }
        let img = drawn(size) { ctx in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = size.width / 2
            if on.contains(.rimGlint) {
                // squash vertically like the rendered (tilted) rim
                ctx.saveGState()
                ctx.translateBy(x: c.x, y: c.y); ctx.scaleBy(x: 1, y: 0.97)
                ctx.setLineCap(.round)
                let steps = 26
                for i in 0..<steps {
                    let t = CGFloat(i) / CGFloat(steps - 1)
                    let a0 = CGFloat.pi * 1.05 + t * CGFloat.pi * 0.5
                    let falloff = sin(t * .pi)
                    ctx.setStrokeColor(UIColor(white: 1, alpha: 0.55 * falloff * falloff * rimAlpha).cgColor)
                    ctx.setLineWidth(0.55 + 0.5 * falloff)
                    ctx.addArc(center: .zero, radius: r * 0.955, startAngle: a0, endAngle: a0 + .pi * 0.5 / CGFloat(steps), clockwise: false)
                    ctx.strokePath()
                }
                // faint bounce light low right
                ctx.setStrokeColor(UIColor(white: 1, alpha: 0.16 * rimAlpha).cgColor)
                ctx.setLineWidth(0.5)
                ctx.addArc(center: .zero, radius: r * 0.955, startAngle: .pi * 0.15, endAngle: .pi * 0.42, clockwise: false)
                ctx.strokePath()
                ctx.restoreGState()
            }
            if on.contains(.dust) {
                var rng = SplitMix(seed: UInt64(variant * 977 + 13))
                ctx.saveGState()
                ctx.translateBy(x: c.x, y: c.y); ctx.rotate(by: angle)
                for _ in 0..<(9 + variant * 2) {
                    let rr = CGFloat(rng.next()).squareRoot() * r * 0.82
                    let a = CGFloat(rng.next()) * .pi * 2
                    let s = 0.25 + CGFloat(rng.next()) * 0.45
                    ctx.setFillColor(UIColor(white: 0.92, alpha: 0.12 + CGFloat(rng.next()) * 0.2).cgColor)
                    ctx.fillEllipse(in: CGRect(x: rr * cos(a) - s / 2, y: rr * sin(a) - s / 2, width: s, height: s))
                }
                // hairline wear scratches on the glass
                for _ in 0..<(1 + variant % 2) {
                    let a = CGFloat(rng.next()) * .pi * 2
                    let rr = r * (0.3 + CGFloat(rng.next()) * 0.4)
                    ctx.setStrokeColor(UIColor(white: 1, alpha: 0.1).cgColor)
                    ctx.setLineWidth(0.25)
                    ctx.addArc(center: .zero, radius: rr, startAngle: a, endAngle: a + 0.5 + CGFloat(rng.next()) * 0.5, clockwise: false)
                    ctx.strokePath()
                }
                ctx.restoreGState()
            }
        }
        if let img { overlayCache[key] = img }
        return img
    }

    // MARK: pages, appearance, state

    func show(keys: [KeyView]) {
        guard let first = keys.first else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        // a page layer is visible when it holds this page's first key's shadow/linkage
        for (i, pl) in pageLayers.enumerated() { pl.isHidden = pageOwners.count > i ? pageOwners[i] !== first : true }
        CATransaction.commit()
    }
    private var pageOwners: [KeyView] = []

    /// The owner re-runs `layout` after an appearance change (off the touch path).
    func setDark(_ d: Bool) { dark = d }

    func setShift(_ s: RigShift) {
        guard s != shift else { return }
        shift = s
        guard on.contains(.basketShift) else { return }
        let to = CATransform3DMakeTranslation(0, shiftOffset(s), 0)
        spring(basket, "transform", from: basket.presentation()?.transform ?? basket.transform, to: to, stiffness: 520, damping: 17)
    }

    private func shiftOffset(_ s: RigShift) -> CGFloat {
        s == .off ? 0 : (s == .locked ? -3.6 : -3.2)
    }

    func setCarriage(column c: Int) {
        guard c != column else { return }
        let prev = column
        column = c
        if on.contains(.escapement) {
            escapeAngle += (c > prev ? -1 : 1) * (.pi * 2 / 22)
            if abs(c - prev) == 1 {
                step(escapeWheel, to: CATransform3DMakeRotation(escapeAngle, 0, 0, 1), duration: 0.05)
            } else {
                CATransaction.begin(); CATransaction.setDisableActions(true)
                escapeWheel.transform = CATransform3DMakeRotation(escapeAngle, 0, 0, 1)
                CATransaction.commit()
            }
        }
        guard on.contains(.carriage), scaleLayer.superlayer != nil else { return }
        let to = CGPoint(x: carriageX(c), y: 0)
        let from = scaleLayer.presentation()?.position ?? scaleLayer.position
        if c < prev - 1 {
            // carriage return: glides home and bumps the margin stop
            spring(scaleLayer, "position", from: from, to: to, stiffness: 160, damping: 16)
        } else {
            // escapement: one quick hop per letter
            spring(scaleLayer, "position", from: from, to: to, stiffness: 1400, damping: 30)
        }
    }

    func ringBell() {
        guard on.contains(.bell), bellLayer.superlayer != nil else { return }
        let h = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        h.values = [0.55, 0.12, 0.86, 0.48, 0.55]   // draw back, hit the dome, rebound
        h.keyTimes = [0, 0.18, 0.45, 0.75, 1]
        h.duration = 0.32
        hammer.add(h, forKey: "strike")
        let shake = CAKeyframeAnimation(keyPath: "position.x")
        let x = bellLayer.position.x
        shake.values = [0, 0.9, -0.8, 0.6, -0.45, 0.3, -0.18, 0.08, 0].map { x + $0 }
        shake.beginTime = CACurrentMediaTime() + 0.05
        shake.duration = 0.8
        bellLayer.add(shake, forKey: "ring")
        for (i, w) in bellWaves.enumerated() {
            let g = CAAnimationGroup()
            let s = CABasicAnimation(keyPath: "transform.scale"); s.fromValue = 0.75; s.toValue = 1.9
            let o = CABasicAnimation(keyPath: "opacity"); o.fromValue = 0.9; o.toValue = 0
            g.animations = [s, o]
            g.duration = 0.7
            g.beginTime = CACurrentMediaTime() + 0.05 + Double(i) * 0.18
            g.timingFunction = CAMediaTimingFunction(name: .easeOut)
            g.fillMode = .backwards
            w.add(g, forKey: "wave")
        }
    }

    // MARK: press / release

    private let pressDip: CGFloat = 3.4

    func press(_ k: KeyView, at p: CGPoint) {
        guard let L = links[ObjectIdentifier(k)] else { return }
        let f = k.faceFrame
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // key tips toward the finger
        var pressed = L.rest
        if on.contains(.keyTilt) {
            let m = (k.bounds.width - f.width) / 2
            let dx = max(-1, min(1, (p.x - m - f.width / 2) / (f.width / 2)))
            let dy = max(-1, min(1, (p.y - m - f.height / 2) / (f.height / 2)))
            let span = max(1, f.width / f.height)
            var t = CATransform3DIdentity
            t.m34 = -1 / 70
            t = CATransform3DRotate(t, dx * 0.26 / span, 0, 1, 0)
            t = CATransform3DRotate(t, -dy * 0.22, 1, 0, 0)
            pressed = CATransform3DConcat(L.rest, t)
        }
        k.layer.removeAnimation(forKey: "bounce")
        k.layer.sublayerTransform = pressed
        if let gl = L.glint {
            gl.removeAllAnimations()
            let drop = renderer.pressDrop * unitPt
            gl.transform = CATransform3DTranslate(CATransform3DMakeRotation(0.38, 0, 0, 1), 0, drop, 0)
            gl.opacity = 0.55
        }
        if let s = L.shadow {
            s.removeAllAnimations()
            s.transform = CATransform3DMakeScale(0.94, 0.9, 1)
            s.opacity = 1
        }
        let quick = 0.035
        if let w = L.wire { step(w, to: L.wirePressed, duration: quick) }
        if let c = L.collar { step(c, keyPath: "position", to: NSValue(cgPoint: CGPoint(x: c.position.x, y: c.position.y + pressDip * 0.8)), duration: quick, model: false) }
        if let c = L.crank { step(c, to: CATransform3DRotate(c.transform, L.crankTurn, 0, 0, 1), duration: quick * 1.5, model: false) }
        if let s = L.spring { step(s, to: CATransform3DMakeScale(1, 0.7, 1), duration: quick) }
        if !L.brackets.isEmpty {
            let m = (k.bounds.width - f.width) / 2
            let dx = max(-1, min(1, (p.x - m - f.width / 2) / (f.width / 2)))
            for (i, b) in L.brackets.enumerated() {
                let side: CGFloat = i == 0 ? -1 : 1
                let drop = 1.8 * (1 + side * dx * 0.55)
                var t = CATransform3DMakeTranslation(0, drop, 0)
                if i == 1 { t = CATransform3DScale(t, -1, 1, 1) }
                step(b, to: t, duration: quick)
            }
            if on.contains(.keyTilt) {
                k.layer.sublayerTransform = CATransform3DRotate(CATransform3DTranslate(L.rest, 0, 0.3, 0), dx * 0.006, 0, 0, 1)
            }
        }
        CATransaction.commit()

        if let b = L.bar, on.contains(.typebars), b < bars.count { strike(bars[b], hold: true) }
        if on.contains(.ribbon), L.bar != nil { popVibrator() }
        if k.spec.kind == .ret, on.contains(.returnLever) { pullReturnLever() }
    }

    func release(_ k: KeyView) {
        guard let L = links[ObjectIdentifier(k)] else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let from = k.layer.presentation()?.sublayerTransform ?? k.layer.sublayerTransform
        k.layer.sublayerTransform = L.rest
        if on.contains(.releaseBounce) {
            // the up image is already showing: start from where the down face sat and overshoot
            let drop = renderer.pressDrop * unitPt
            let a = CASpringAnimation(keyPath: "sublayerTransform")
            a.fromValue = NSValue(caTransform3D: CATransform3DConcat(from, CATransform3DMakeTranslation(0, drop, 0)))
            a.toValue = NSValue(caTransform3D: L.rest)
            a.stiffness = 900; a.damping = 14; a.mass = 0.6
            a.duration = a.settlingDuration
            k.layer.add(a, forKey: "bounce")
        }
        if let gl = L.glint {
            spring(gl, "transform", from: gl.transform, to: CATransform3DIdentity, stiffness: 700, damping: 16)
            gl.opacity = 1
        }
        if let s = L.shadow {
            spring(s, "transform", from: s.transform, to: CATransform3DIdentity, stiffness: 700, damping: 16)
            s.opacity = 0.75
        }
        if let w = L.wire { spring(w, "transform", from: L.wirePressed, to: L.wireRest, stiffness: 800, damping: 12) }
        if let c = L.collar {
            spring(c, "position", from: c.presentation()?.position ?? c.position, to: c.position, stiffness: 800, damping: 12)
        }
        if let c = L.crank {
            spring(c, "transform", from: c.presentation()?.transform ?? c.transform, to: c.transform, stiffness: 700, damping: 11)
        }
        if let s = L.spring { spring(s, "transform", from: s.transform, to: CATransform3DIdentity, stiffness: 600, damping: 8) }
        if let b = L.bar, on.contains(.typebars), b < bars.count {
            // the bar falls back onto the felt rest and bounces once
            let bar = bars[b]
            let from = bar.presentation()?.transform ?? hangPose(bar)
            spring(bar, "transform", from: from, to: CATransform3DIdentity, stiffness: 420, damping: 9)
        }
        for (i, b) in L.brackets.enumerated() {
            spring(b, "transform", from: b.presentation()?.transform ?? b.transform,
                   to: i == 1 ? CATransform3DMakeScale(-1, 1, 1) : CATransform3DIdentity, stiffness: 520, damping: 11)
        }
        CATransaction.commit()
    }

    // MARK: animation helpers

    /// Snap a layer's transform to a new value with a very short ease (the press).
    /// `model: false` leaves the model value alone so the release springs back to it.
    private func step(_ l: CALayer, keyPath: String = "transform", to v: Any, duration: CFTimeInterval, model: Bool = true) {
        let a = CABasicAnimation(keyPath: keyPath)
        a.fromValue = l.presentation()?.value(forKeyPath: keyPath) ?? l.value(forKeyPath: keyPath)
        a.toValue = v
        a.duration = duration
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        if model {
            l.setValue(v, forKeyPath: keyPath)
        } else {
            // hold the pressed pose until release replaces the animation
            a.fillMode = .forwards
            a.isRemovedOnCompletion = false
        }
        l.add(a, forKey: "press")
    }

    private func step(_ l: CALayer, to t: CATransform3D, duration: CFTimeInterval, model: Bool = true) {
        step(l, keyPath: "transform", to: NSValue(caTransform3D: t), duration: duration, model: model)
    }

    private func spring(_ l: CALayer, _ keyPath: String, from: Any, to: Any, stiffness: CGFloat, damping: CGFloat) {
        let a = CASpringAnimation(keyPath: keyPath)
        let wrap: (Any) -> Any = { v in
            if let t = v as? CATransform3D { return NSValue(caTransform3D: t) }
            if let p = v as? CGPoint { return NSValue(cgPoint: p) }
            return v
        }
        a.fromValue = wrap(from)
        a.toValue = wrap(to)
        a.stiffness = stiffness
        a.damping = damping
        a.mass = 0.5
        a.duration = a.settlingDuration
        l.removeAnimation(forKey: "press")
        l.setValue(wrap(to), forKeyPath: keyPath)
        l.add(a, forKey: "spring")
    }

    /// While its key is held a bar stays part-way up its swing, as on a real machine.
    private func hangPose(_ bar: CALayer) -> CATransform3D {
        let lean = (bounds.width / 2 - bar.position.x) / bounds.width
        return CATransform3DMakeAffineTransform(CGAffineTransform(rotationAngle: lean * 0.22).scaledBy(x: 1, y: 0.86))
    }

    /// Swing up to the printing point, rebound off the platen, and either settle back
    /// on the rest or (`hold`) hang part-way up until the key is let go.
    private func strike(_ bar: CALayer, hold: Bool) {
        let W = bounds.width
        let lean = (W / 2 - bar.position.x) / W
        let strike = CATransform3DMakeAffineTransform(CGAffineTransform(rotationAngle: lean * 0.95).scaledBy(x: 1, y: 0.58))
        let rebound = CATransform3DMakeAffineTransform(CGAffineTransform(rotationAngle: lean * 0.05).scaledBy(x: 1, y: 0.95))
        let end = hold ? hangPose(bar) : CATransform3DIdentity
        let a = CAKeyframeAnimation(keyPath: "transform")
        a.values = [bar.presentation()?.transform ?? CATransform3DIdentity, strike, rebound, end].map { NSValue(caTransform3D: $0) }
        a.keyTimes = [0, 0.3, 0.65, 1]
        a.timingFunctions = [CAMediaTimingFunction(name: .easeIn), CAMediaTimingFunction(name: .easeOut),
                             CAMediaTimingFunction(name: .easeInEaseOut)]
        a.duration = 0.17
        if hold {
            a.fillMode = .forwards
            a.isRemovedOnCompletion = false
        }
        bar.removeAnimation(forKey: "spring")
        bar.add(a, forKey: "press")
    }

    private func popVibrator() {
        let a = CAKeyframeAnimation(keyPath: "transform.translation.y")
        a.values = [0, -4.2, 0.4, 0]
        a.keyTimes = [0, 0.3, 0.7, 1]
        a.duration = 0.15
        vibrator.add(a, forKey: "pop")
    }

    private func pullReturnLever() {
        let a = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        a.values = [-0.08, -0.5, 0.0, -0.11, -0.08]
        a.keyTimes = [0, 0.3, 0.6, 0.82, 1]
        a.duration = 0.42
        crLever.add(a, forKey: "pull")
        ratchetAngle += .pi * 2 / 22
        step(lineRatchet, to: CATransform3DMakeRotation(ratchetAngle, 0, 0, 1), duration: 0.12)
    }
}

/// Small deterministic generator so every key's variation is stable between launches.
private struct SplitMix {
    private var s: UInt64
    init(seed: UInt64) { s = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> Double {
        s = s &+ 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}
