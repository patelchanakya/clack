import UIKit

/// Every arcade detail, each switchable (docs/design/themes/arcade.md). All on by default;
/// debug builds of the app can turn any off with `-clackArcadeOff plexi,bolts` (stored in the
/// App Group so the keyboard sees it).
public struct ArcadeDetail: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let deck = ArcadeDetail(rawValue: 1 << 0)
    public static let plexi = ArcadeDetail(rawValue: 1 << 1)
    public static let tmolding = ArcadeDetail(rawValue: 1 << 2)
    public static let bolts = ArcadeDetail(rawValue: 1 << 3)
    public static let led = ArcadeDetail(rawValue: 1 << 4)
    public static let bleed = ArcadeDetail(rawValue: 1 << 5)
    public static let microswitch = ArcadeDetail(rawValue: 1 << 6)
    public static let wear = ArcadeDetail(rawValue: 1 << 7)
    public static let variance = ArcadeDetail(rawValue: 1 << 8)
    public static let credits = ArcadeDetail(rawValue: 1 << 9)
    public static let startFlash = ArcadeDetail(rawValue: 1 << 10)
    public static let attract = ArcadeDetail(rawValue: 1 << 11)
    public static let all = ArcadeDetail(rawValue: (1 << 12) - 1)

    static let names: [String: ArcadeDetail] = [
        "deck": .deck, "plexi": .plexi, "tmolding": .tmolding, "bolts": .bolts, "led": .led,
        "bleed": .bleed, "microswitch": .microswitch, "wear": .wear, "variance": .variance,
        "credits": .credits, "startFlash": .startFlash, "attract": .attract,
    ]
    static let storeKey = "arcadeDetailOff"

    /// `.all` minus a comma list of names ("plexi,bolts").
    public static func parse(off csv: String?) -> ArcadeDetail {
        var d = ArcadeDetail.all
        for n in (csv ?? "").split(separator: ",") {
            if let f = names[n.trimmingCharacters(in: .whitespaces)] { d.remove(f) }
        }
        return d
    }

    public static var current: ArcadeDetail { parse(off: SetupStatus.shared?.string(forKey: storeKey)) }

    /// Debug: which details to switch off ("" or nil turns everything back on).
    public static func setOff(_ csv: String?) { SetupStatus.shared?.set(csv, forKey: storeKey) }
}

/// A view that never takes touches (the keyboard view does its own hit testing).
private final class InertView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isOpaque = false
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// The arcade control panel around the keys. `under` sits below every key (deck, light bleed,
/// microswitch windows); `over` sits above them (bezel wear, credit counter).
///
/// Press path: image swaps, alpha changes and at most two Core Animation animations;
/// everything drawn here is drawn once per layout size.
final class ArcadePanel {
    let under: UIView = InertView()
    let over: UIView = InertView()
    private let renderer: KeyRenderer
    let detail: ArcadeDetail

    private let deckView = UIImageView()
    private var deckSize: CGSize = .zero
    private var unit: CGFloat = 0
    private var scale: CGFloat = 3

    private struct Parts { let microswitch: UIImageView; let wear: UIImageView }
    private var parts: [ObjectIdentifier: Parts] = [:]
    private var switchUp: UIImage?, switchDown: UIImage?

    private var bleedPool: [UIImageView] = []
    private var nextBleed = 0
    private var bleedFor: [ObjectIdentifier: UIImageView] = [:]
    private var bleedCache: [String: UIImage] = [:]

    private let coinDoors = [UIImageView(), UIImageView()]
    private let creditLabel = UIImageView()
    private let display = UIImageView()
    private var digitViews: [UIImageView] = []
    private var digitImages: [UIImage] = []
    private var shownDigits: [Int] = []
    private var credits: Int
    private weak var startKey: KeyView?

    init(renderer: KeyRenderer, detail: ArcadeDetail = .current) {
        self.renderer = renderer
        self.detail = detail
        // the credit counter starts from this keyboard's lifetime strikes (App Group, Full Access)
        credits = ClackStore.shared.lifetimeStrikes(renderer.theme)
        deckView.contentMode = .scaleToFill
        under.addSubview(deckView)
        for _ in 0..<10 {
            let b = UIImageView()
            b.alpha = 0
            under.addSubview(b)
            bleedPool.append(b)
        }
        coinDoors.forEach { over.addSubview($0) }
        over.addSubview(creditLabel)
        over.addSubview(display)
        for _ in 0..<5 {
            let d = UIImageView()
            over.addSubview(d)
            digitViews.append(d)
        }
    }

    // MARK: layout

    func layout(bounds: CGRect, pages: [[KeyView]], visible: [KeyView], firstRowTop: CGFloat,
                unit: CGFloat, screenScale: CGFloat) {
        under.frame = bounds
        over.frame = bounds
        let sizeChanged = unit != self.unit || bounds.size != deckSize
        self.unit = unit
        scale = screenScale
        if sizeChanged {
            switchUp = renderer.sprite("ar_switch_up", unit: unit, screenScale: screenScale)
            switchDown = renderer.sprite("ar_switch_down", unit: unit, screenScale: screenScale)
            bleedCache = [:]
            bakeDeck(size: bounds.size, firstRowTop: firstRowTop)
        }
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func rnd() -> CGFloat {   // deterministic: the same key is imperfect the same way every time
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
        }
        let wears = sizeChanged || wearImages.isEmpty ? makeWear(unit: unit) : wearImages
        wearImages = wears
        for keys in pages {
            for k in keys {
                let id = ObjectIdentifier(k)
                let p = parts[id] ?? {
                    let p = Parts(microswitch: UIImageView(), wear: UIImageView())
                    under.addSubview(p.microswitch)
                    over.addSubview(p.wear)
                    parts[id] = p
                    return p
                }()
                let f = k.faceFrame
                let r1 = rnd(), r2 = rnd(), r3 = rnd(), r4 = rnd(), r5 = rnd()
                // the bottom row's windows would fall under the system's globe/mic strip
                if detail.contains(.microswitch), k.row < 3, let up = switchUp {
                    p.microswitch.image = k.isPressed ? switchDown : up
                    p.microswitch.bounds = CGRect(origin: .zero, size: up.size)
                    // the window sits just under the bezel: its top edge tucks behind the button
                    p.microswitch.center = CGPoint(x: f.midX, y: f.maxY + unit * 0.08)
                } else {
                    p.microswitch.image = nil
                }
                if detail.contains(.wear), !wears.isEmpty, k.spec.width <= 1.05 {
                    let w = wears[Int(r1 * CGFloat(wears.count)) % wears.count]
                    p.wear.image = w
                    p.wear.transform = .identity
                    p.wear.bounds = CGRect(origin: .zero, size: w.size)
                    p.wear.center = CGPoint(x: f.midX, y: f.midY)
                    p.wear.transform = CGAffineTransform(rotationAngle: r2 * .pi * 2)
                    p.wear.alpha = 0.35 + 0.6 * r3
                } else {
                    p.wear.image = nil
                }
                if detail.contains(.variance) {
                    k.legendJitter = CGAffineTransform(translationX: (r4 - 0.5) * 0.8, y: (r5 - 0.5) * 0.6)
                        .rotated(by: (r2 - 0.5) * 0.056)
                    k.glowPeak = 0.82 + 0.18 * r3
                } else {
                    k.legendJitter = .identity
                    k.glowPeak = 1
                }
                k.glowView.isHidden = !detail.contains(.led)
                if detail.contains(.bleed) { _ = bleed(for: k) }   // drawn now, never on a press
                if case .ret = k.spec.kind, keys.contains(where: { $0 === k }), visible.contains(where: { $0 === k }) {
                    startKey = k
                }
            }
        }
        show(keys: visible)
        layoutCredits(bounds: bounds, firstRowTop: firstRowTop)
    }

    private var wearImages: [UIImage] = []

    func show(keys: [KeyView]) {
        let visible = Set(keys.map(ObjectIdentifier.init))
        for (id, p) in parts {
            let hidden = !visible.contains(id)
            p.microswitch.isHidden = hidden
            p.wear.isHidden = hidden
        }
        startKey = keys.first { if case .ret = $0.spec.kind { return true }; return false }
        startAttract()
    }

    // MARK: press

    func press(_ k: KeyView) {
        let id = ObjectIdentifier(k)
        if let p = parts[id], detail.contains(.microswitch) { p.microswitch.image = switchDown }
        if detail.contains(.bleed), let img = bleed(for: k) {
            let b = bleedPool[nextBleed]
            nextBleed = (nextBleed + 1) % bleedPool.count
            b.layer.removeAllAnimations()
            b.image = img
            b.bounds = CGRect(origin: .zero, size: img.size)
            b.center = CGPoint(x: k.faceFrame.midX, y: k.faceFrame.midY + unit * 0.06)
            b.alpha = k.glowPeak
            bleedFor[id] = b
        }
        if case .ret = k.spec.kind, detail.contains(.led) {
            k.glowView.layer.removeAnimation(forKey: "attract")
            if detail.contains(.startFlash) {
                // a start button blinks to acknowledge the press
                let f = CAKeyframeAnimation(keyPath: "opacity")
                f.values = [1, 0.12, 1, 0.12, 1]
                f.keyTimes = [0, 0.25, 0.5, 0.75, 1]
                f.duration = 0.36
                k.glowView.layer.add(f, forKey: "flash")
            }
        }
        if detail.contains(.credits) {
            credits += 1
            showCredits()
        }
    }

    func release(_ k: KeyView) {
        let id = ObjectIdentifier(k)
        if let p = parts[id], detail.contains(.microswitch) { p.microswitch.image = switchUp }
        if let b = bleedFor.removeValue(forKey: id) {
            UIView.animate(withDuration: k.glowFade, delay: 0, options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]) {
                b.alpha = 0
            }
        }
        if case .ret = k.spec.kind { startAttract(after: 0.6) }
    }

    /// Idle "insert coin" pulse on the start button's lamp, capped at a low frame rate.
    private func startAttract(after delay: CFTimeInterval = 0) {
        guard detail.contains(.attract), detail.contains(.led), let k = startKey else { return }
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = 0.06
        a.toValue = 0.42
        a.duration = 1.1
        a.autoreverses = true
        a.repeatCount = .infinity
        a.beginTime = CACurrentMediaTime() + delay
        a.fillMode = .backwards
        a.isRemovedOnCompletion = false
        a.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 12, preferred: 12)
        k.glowView.layer.add(a, forKey: "attract")
    }

    // MARK: drawing (once per size)

    /// Glow spilling onto the deck around a lit button, in the cap's colour.
    private func bleed(for k: KeyView) -> UIImage? {
        let cap = renderer.capAsset(for: k.spec, row: k.row)
        let w = k.faceFrame.width + unit * 3.2, h = k.faceFrame.height + unit * 3.2
        let key = "\(cap)-\(Int(w))-\(Int(h))"
        if let i = bleedCache[key] { return i }
        let tint = renderer.ledTint(cap)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = scale
        let img = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt).image { ctx in
            let c = ctx.cgContext
            let colors = [tint.withAlphaComponent(0.95).cgColor, tint.withAlphaComponent(0.6).cgColor,
                          tint.withAlphaComponent(0.18).cgColor, tint.withAlphaComponent(0).cgColor] as CFArray
            guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors,
                                     locations: [0, 0.42, 0.7, 1]) else { return }
            // stretched for pills: an ellipse the length of the button
            c.translateBy(x: w / 2, y: h / 2)
            c.scaleBy(x: w / h, y: 1)
            c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: h / 2, options: [])
        }
        bleedCache[key] = img
        return img
    }

    /// Bezel scuffs: fine bright scratches and grime on the ring a player's thumb rubs.
    private func makeWear(unit: CGFloat) -> [UIImage] {
        let d = unit * 2
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = scale
        var seed: UInt64 = 7
        func rnd() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
        }
        return (0..<3).map { _ in
            UIGraphicsImageRenderer(size: CGSize(width: d, height: d), format: fmt).image { ctx in
                let c = ctx.cgContext
                let o = CGPoint(x: d / 2, y: d / 2)
                c.setLineCap(.round)
                for i in 0..<46 {
                    let r = d / 2 * (0.76 + 0.2 * rnd())
                    let a0 = rnd() * .pi * 2
                    let span = 0.05 + 0.35 * rnd()
                    let grime = i % 5 == 0
                    c.setStrokeColor(grime ? UIColor(white: 0, alpha: 0.28 * rnd()).cgColor
                                           : UIColor(white: 1, alpha: 0.08 + 0.25 * rnd()).cgColor)
                    c.setLineWidth(grime ? 0.9 : 0.35)
                    c.addArc(center: o, radius: r, startAngle: a0, endAngle: a0 + span, clockwise: false)
                    c.strokePath()
                }
                // a polished thumb spot, front-left, where the ring is rubbed brightest
                let spot = CGRect(x: d * 0.12, y: d * 0.6, width: d * 0.28, height: d * 0.22)
                c.setFillColor(UIColor(white: 1, alpha: 0.06).cgColor)
                c.fillEllipse(in: spot)
            }
        }
    }

    /// Laminate, plexi, T-molding and bolts in one static image, drawn off the main thread.
    private func bakeDeck(size: CGSize, firstRowTop: CGFloat) {
        deckSize = size
        guard detail.contains(.deck), size.width > 0 else { deckView.image = nil; return }
        deckView.frame = CGRect(origin: .zero, size: size)
        let bolt = detail.contains(.bolts) ? renderer.sprite("ar_bolt", unit: unit, screenScale: scale) : nil
        let detail = self.detail, scale = self.scale, unit = self.unit
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let img = Self.drawDeck(size: size, scale: scale, unit: unit, firstRowTop: firstRowTop,
                                    detail: detail, bolt: bolt)
            DispatchQueue.main.async {
                guard let self, self.deckSize == size else { return }
                UIView.transition(with: self.deckView, duration: 0.12, options: .transitionCrossDissolve) {
                    self.deckView.image = img
                }
            }
        }
    }

    /// How far up from the keyboard's bottom edge the deck dissolves into the glass, in points.
    /// iOS draws its globe/mic strip below the keyboard and a keyboard can't paint there, so the
    /// deck has no hard bottom edge: it fades into whatever glass iOS shows (light or dark).
    static let bottomFade: CGFloat = 18

    /// The deck's outline: inset from the keyboard glass with gentle top corners. The sides run
    /// past the bottom of the canvas, so no bottom edge or bottom molding is drawn.
    static func deckPath(size: CGSize) -> UIBezierPath {
        let r = CGRect(x: 1.5, y: 1.5, width: size.width - 3, height: size.height + 8)
        let top: CGFloat = 14
        let p = UIBezierPath()
        p.move(to: CGPoint(x: r.minX + top, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - top, y: r.minY))
        p.addArc(withCenter: CGPoint(x: r.maxX - top, y: r.minY + top), radius: top, startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + top))
        p.addArc(withCenter: CGPoint(x: r.minX + top, y: r.minY + top), radius: top, startAngle: .pi, endAngle: -.pi / 2, clockwise: true)
        p.close()
        return p
    }

    private static func load(_ name: String, _ ext: String) -> UIImage? {
        Bundle.clackKit.url(forResource: name, withExtension: ext).flatMap { UIImage(contentsOfFile: $0.path) }
    }

    private static func aspectFill(_ img: CGSize, in r: CGRect) -> CGRect {
        let s = max(r.width / img.width, r.height / img.height)
        let w = img.width * s, h = img.height * s
        return CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
    }

    static func drawDeck(size: CGSize, scale: CGFloat, unit: CGFloat, firstRowTop: CGFloat,
                         detail: ArcadeDetail, bolt: UIImage?) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = scale
        fmt.opaque = false
        let path = deckPath(size: size)
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            let c = ctx.cgContext
            c.saveGState()
            path.addClip()
            let bounds = path.bounds
            if let lam = load("ar_deck", "jpg") { lam.draw(in: aspectFill(lam.size, in: bounds)) }
            // the T-molding casts a thin shadow onto the deck
            if detail.contains(.tmolding) {
                c.setShadow(offset: CGSize(width: 0, height: 1), blur: 4, color: UIColor(white: 0, alpha: 0.7).cgColor)
                c.setStrokeColor(UIColor.black.cgColor)
                c.setLineWidth(5)
                c.addPath(path.cgPath)
                c.strokePath()
                c.setShadow(offset: .zero, blur: 0)
            }
            if detail.contains(.plexi), let pl = load("ar_plexi", "png") { pl.draw(in: aspectFill(pl.size, in: bounds)) }
            c.restoreGState()
            if detail.contains(.tmolding) {
                // ribbed black T-molding: base, a satin crown, a groove, a lip catching the light
                let w: CGFloat = 3.4
                let inner = UIBezierPath(cgPath: path.cgPath)
                c.saveGState()
                path.addClip()
                c.setLineWidth(w * 2)
                c.setStrokeColor(UIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1).cgColor)
                c.addPath(inner.cgPath); c.strokePath()
                c.setLineWidth(w * 1.1)
                c.setStrokeColor(UIColor(white: 0.2, alpha: 1).cgColor)
                c.addPath(inner.cgPath); c.strokePath()
                c.setLineWidth(0.5)
                c.setStrokeColor(UIColor(white: 0, alpha: 0.9).cgColor)
                c.addPath(inner.cgPath); c.strokePath()
                c.restoreGState()
                // highlight along the upper inside edge only (light from the top left)
                c.saveGState()
                let hl = deckPath(size: size)
                hl.apply(CGAffineTransform(translationX: 0, y: 0))
                c.addPath(hl.cgPath)
                c.replacePathWithStrokedPath()
                c.clip()
                let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                   colors: [UIColor(white: 1, alpha: 0.35).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray,
                                   locations: [0, 1])!
                c.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width * 0.6, y: size.height), options: [])
                c.restoreGState()
            }
            if let bolt {
                // carriage bolts where no button stands: the top corners and the ends of row 2
                let cell = (size.width - 6) / 10
                let row2 = firstRowTop + unit + (size.height - 10 - unit - firstRowTop - unit) / 3
                let pts = [CGPoint(x: 11, y: 11), CGPoint(x: size.width - 11, y: 11),
                           CGPoint(x: 3 + cell * 0.25, y: row2), CGPoint(x: size.width - 3 - cell * 0.25, y: row2)]
                let s = min(bolt.size.width, cell * 0.5 / 1.0 * 1.6)
                for p in pts {
                    bolt.draw(in: CGRect(x: p.x - s / 2, y: p.y - s / 2, width: s, height: s))
                }
            }
            // erase the bottom strip with a gradient: laminate, plexi and side molding all dissolve
            let f = min(bottomFade, size.height / 4)
            c.saveGState()
            c.setBlendMode(.destinationOut)
            let fade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 1).cgColor] as CFArray,
                                  locations: [0, 1])!
            c.drawLinearGradient(fade, start: CGPoint(x: 0, y: size.height - f), end: CGPoint(x: 0, y: size.height),
                                 options: [.drawsAfterEndLocation])
            c.restoreGState()
        }
    }

    // MARK: credits

    private func layoutCredits(bounds: CGRect, firstRowTop: CGFloat) {
        let views: [UIView] = coinDoors + [creditLabel, display] + digitViews
        let h = min(22, firstRowTop - 9)
        guard detail.contains(.credits), h >= 12 else { views.forEach { $0.isHidden = true }; return }
        views.forEach { $0.isHidden = false }
        let y = max(4, (firstRowTop - h) / 2 - 1)
        // coin doors, left
        var x: CGFloat = 22
        if let door = renderer.sprite("ar_coindoor", unit: h / 1.9, screenScale: scale) {
            for d in coinDoors {
                d.image = door
                d.frame = CGRect(x: x, y: y + h / 2 - door.size.height / 2, width: door.size.width, height: door.size.height)
                x += door.size.width - 2
            }
        }
        // LED display, right
        let dh = h * 0.86, dw = dh * 0.58
        let pad: CGFloat = 4
        let dispW = dw * 5 + pad * 2 + 4
        let dispX = bounds.width - 22 - dispW
        display.frame = CGRect(x: dispX, y: y + (h - dh - 6) / 2, width: dispW, height: dh + 6)
        display.image = Self.displayImage(size: display.frame.size, digit: CGSize(width: dw, height: dh), pad: pad, scale: scale)
        digitImages = (0...9).map { Self.digitImage($0, size: CGSize(width: dw, height: dh), scale: scale) }
        for (i, v) in digitViews.enumerated() {
            v.frame = CGRect(x: dispX + pad + 2 + CGFloat(i) * dw, y: display.frame.minY + 3, width: dw, height: dh)
        }
        let label = Self.labelImage("CREDIT", height: h * 0.42, scale: scale)
        creditLabel.image = label
        creditLabel.frame = CGRect(x: dispX - label.size.width - 5, y: y + (h - label.size.height) / 2,
                                   width: label.size.width, height: label.size.height)
        shownDigits = []
        showCredits()
    }

    /// Swaps only the digits that changed.
    private func showCredits() {
        guard !digitImages.isEmpty else { return }
        var n = credits % 100_000
        var ds = [Int](repeating: 0, count: 5)
        for i in (0..<5).reversed() { ds[i] = n % 10; n /= 10 }
        let lead = ds.firstIndex { $0 != 0 } ?? 4
        for i in 0..<5 where shownDigits.count != 5 || shownDigits[i] != ds[i] || i == lead - 1 {
            digitViews[i].image = i < lead ? nil : digitImages[ds[i]]
        }
        shownDigits = ds
    }

    private static let segments: [[Int]] = [
        [0, 1, 2, 4, 5, 6], [2, 5], [0, 2, 3, 4, 6], [0, 2, 3, 5, 6], [1, 2, 3, 5],
        [0, 1, 3, 5, 6], [0, 1, 3, 4, 5, 6], [0, 2, 5], [0, 1, 2, 3, 4, 5, 6], [0, 1, 2, 3, 5, 6],
    ]

    /// Seven slanted segments: 0 top, 1 top-left, 2 top-right, 3 middle, 4 bottom-left, 5 bottom-right, 6 bottom.
    private static func segmentPaths(_ s: CGSize) -> [UIBezierPath] {
        let t = s.width * 0.17, w = s.width, h = s.height
        let m = t * 0.5, gap: CGFloat = 0.5
        func horiz(_ y: CGFloat) -> UIBezierPath {
            let p = UIBezierPath()
            p.move(to: CGPoint(x: m + gap, y: y)); p.addLine(to: CGPoint(x: m + t / 2, y: y - t / 2))
            p.addLine(to: CGPoint(x: w - m - t / 2, y: y - t / 2)); p.addLine(to: CGPoint(x: w - m - gap, y: y))
            p.addLine(to: CGPoint(x: w - m - t / 2, y: y + t / 2)); p.addLine(to: CGPoint(x: m + t / 2, y: y + t / 2))
            p.close(); return p
        }
        func vert(_ x: CGFloat, _ y0: CGFloat, _ y1: CGFloat) -> UIBezierPath {
            let p = UIBezierPath()
            p.move(to: CGPoint(x: x, y: y0 + gap)); p.addLine(to: CGPoint(x: x + t / 2, y: y0 + t / 2))
            p.addLine(to: CGPoint(x: x + t / 2, y: y1 - t / 2)); p.addLine(to: CGPoint(x: x, y: y1 - gap))
            p.addLine(to: CGPoint(x: x - t / 2, y: y1 - t / 2)); p.addLine(to: CGPoint(x: x - t / 2, y: y0 + t / 2))
            p.close(); return p
        }
        let top = t / 2 + 0.5, mid = h / 2, bot = h - t / 2 - 0.5
        let l = m, r = w - m
        let paths = [horiz(top), vert(l, top, mid), vert(r, top, mid), horiz(mid), vert(l, mid, bot), vert(r, mid, bot), horiz(bot)]
        let slant = CGAffineTransform(a: 1, b: 0, c: -0.08, d: 1, tx: h * 0.04, ty: 0)
        paths.forEach { $0.apply(slant) }
        return paths
    }

    static func digitImage(_ n: Int, size: CGSize, scale: CGFloat) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = scale
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            let c = ctx.cgContext
            let red = UIColor(red: 1, green: 0.16, blue: 0.08, alpha: 1)
            c.setShadow(offset: .zero, blur: size.height * 0.18, color: red.withAlphaComponent(0.9).cgColor)
            red.setFill()
            let paths = segmentPaths(size)
            for i in segments[n] { paths[i].fill() }
            c.setShadow(offset: .zero, blur: 0)
            UIColor(red: 1, green: 0.75, blue: 0.65, alpha: 0.55).setFill()   // hot centre of each lit segment
            for i in segments[n] {
                let p = UIBezierPath(cgPath: paths[i].cgPath)
                let b = p.bounds
                p.apply(CGAffineTransform(translationX: -b.midX, y: -b.midY).scaledBy(x: 0.55, y: 0.55)
                    .concatenating(CGAffineTransform(translationX: b.midX, y: b.midY)))
                p.fill()
            }
        }
    }

    /// Dark smoked window with every segment ghosted (unlit LEDs show through the filter).
    static func displayImage(size: CGSize, digit: CGSize, pad: CGFloat, scale: CGFloat) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = scale
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            let c = ctx.cgContext
            let r = CGRect(origin: .zero, size: size)
            let outer = UIBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 3)
            UIColor(white: 0.62, alpha: 1).setFill(); outer.fill()      // chrome bezel
            let inner = UIBezierPath(roundedRect: r.insetBy(dx: 1.6, dy: 1.6), cornerRadius: 2)
            UIColor(red: 0.07, green: 0.01, blue: 0.01, alpha: 1).setFill(); inner.fill()
            c.saveGState()
            c.translateBy(x: pad + 2, y: 3)
            UIColor(red: 1, green: 0.2, blue: 0.1, alpha: 0.09).setFill()
            for i in 0..<5 {
                for p in segmentPaths(digit) {
                    let q = UIBezierPath(cgPath: p.cgPath)
                    q.apply(CGAffineTransform(translationX: CGFloat(i) * digit.width, y: 0))
                    q.fill()
                }
            }
            c.restoreGState()
            // filter glass sheen
            c.saveGState()
            inner.addClip()
            UIColor(white: 1, alpha: 0.07).setFill()
            UIBezierPath(rect: CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.4)).fill()
            c.restoreGState()
        }
    }

    /// Small printed panel label.
    static func labelImage(_ text: String, height: CGFloat, scale: CGFloat) -> UIImage {
        let font = UIFont(name: "AvenirNextCondensed-Heavy", size: height) ?? .boldSystemFont(ofSize: height)
        let a = NSAttributedString(string: text, attributes: [
            .font: font, .kern: height * 0.12,
            .foregroundColor: UIColor(red: 1, green: 0.84, blue: 0.15, alpha: 1),
        ])
        let sz = a.size()
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = scale
        return UIGraphicsImageRenderer(size: CGSize(width: ceil(sz.width), height: ceil(sz.height)), format: fmt).image { _ in
            a.draw(at: .zero)
        }
    }
}
