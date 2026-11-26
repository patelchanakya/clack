import UIKit

/// Pre-rendered Blender assets. Every key image is rendered at `ppu` pixels per
/// Blender unit, with the key face 2 units across and `insets` units of shadow room
/// around it (0.8 on every side unless a theme says otherwise).
///
/// Performance contract (applies to every future theme): nothing on the key-press
/// path decodes, scales or allocates images. Sources are decoded once; per-size
/// images are resampled once per layout and cached; legends are pre-rendered.
public final class KeyRenderer {
    public let theme: ThemeID
    private static var cache: [ThemeID: KeyRenderer] = [:]
    private static let lock = NSLock()

    /// One renderer per theme, built on first use. A theme whose images aren't in the
    /// bundle yet falls back to the Typewriter so the keyboard never shows blank keys.
    public static func shared(_ id: ThemeID) -> KeyRenderer {
        lock.lock(); defer { lock.unlock() }
        if let r = cache[id] { return r }
        let r = KeyRenderer(theme: id) ?? (id == .typewriter ? nil : cache[.typewriter] ?? KeyRenderer(theme: .typewriter))
        guard let r else { fatalError("typewriter assets missing") }
        cache[id] = r
        cache[r.theme] = r
        return r
    }

    /// Source pixels per Blender unit (arcade and register sources are rendered smaller: see their design notes).
    private(set) var ppu: CGFloat
    /// Units of shadow (and, for the register, stem) room around each key face.
    private(set) var insets: UIEdgeInsets
    private(set) var pressDrop: CGFloat            // units the face moves down on screen when pressed

    private let sources: [String: CGImage]

    let legend: UIColor
    /// Where the legend sits on the face (fraction of face height from the top) and how
    /// big it is. Tall sculpted caps have a smaller top that sits higher than the face centre.
    let legendCenterY: CGFloat
    let legendScale: CGFloat

    /// Image name (without _up/_down) for a key's cap. `row` is the key's row on its page.
    func capAsset(for key: KeySpec, row: Int = 0) -> String {
        switch theme {
        case .arcade:
            switch key.kind {
            case .char: return ["ar_blue", "ar_yellow", "ar_green"][min(max(row, 0), 2)]
            case .delete: return "ar_red"
            case .space: return "ar_bar"
            case .ret: return "ar_start"
            default: return "ar_white"
            }
        case .typewriter:
            return key.kind == .delete ? "key_round_red" : "key_round_black"
        case .mechanical:
            switch key.kind {
            case .ret: return "key_sq_orange"
            case .char: return "key_sq_cream"
            default: return key.width > 1.05 && key.kind == .space ? "key_sq_cream" : "key_sq_grey"
            }
        case .cashRegister:
            switch key.kind {
            case .delete: return "cr_key_red"
            case .space: return "cr_key_ivory"
            case .char(let c):
                // two ivory stocks, so the bank looks like it has been in a shop for decades
                guard CashRegisterDetail.current.contains(.wear) else { return "cr_key_ivory" }
                let h = c.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xffff }
                return h % 3 == 0 ? "cr_key_aged" : "cr_key_ivory"
            default: return "cr_key_black"
            }
        }
    }

    /// Glint image (without _up/_down_glint) for a cap: arcade caps of one shape share theirs.
    func glintAsset(_ cap: String) -> String {
        ["ar_blue", "ar_yellow", "ar_green"].contains(cap) ? "ar_cc" : cap
    }

    /// LED light-only image (without _up/_down) for a cap, if it has a lamp inside.
    func ledAsset(_ cap: String) -> String? {
        guard theme == .arcade else { return nil }
        return ["ar_white", "ar_red"].contains(cap) ? "ar_led_cv" : "ar_led_cc"
    }

    /// Colour the LED takes through the cap's plastic.
    func ledTint(_ cap: String) -> UIColor {
        switch cap {
        case "ar_blue": return UIColor(red: 0.25, green: 0.55, blue: 1, alpha: 1)
        case "ar_yellow": return UIColor(red: 1, green: 0.84, blue: 0.2, alpha: 1)
        case "ar_green": return UIColor(red: 0.25, green: 1, blue: 0.45, alpha: 1)
        case "ar_red": return UIColor(red: 1, green: 0.2, blue: 0.12, alpha: 1)
        case "ar_start": return UIColor(red: 1, green: 0.55, blue: 0.08, alpha: 1)
        default: return UIColor(red: 1, green: 0.97, blue: 0.9, alpha: 1)
        }
    }

    private static func assetNames(_ id: ThemeID) -> [String] {
        let caps: [String]
        switch id {
        case .typewriter: caps = ["key_round_black", "key_round_red"]
        case .mechanical: caps = ["key_sq_cream", "key_sq_grey", "key_sq_orange"]
        case .cashRegister: caps = ["cr_key_ivory", "cr_key_aged", "cr_key_red", "cr_key_black"]
        case .arcade:
            let c = ["ar_blue", "ar_yellow", "ar_green", "ar_white", "ar_red", "ar_bar", "ar_start"]
            let g = ["ar_cc", "ar_white", "ar_red", "ar_bar", "ar_start", "ar_led_cc", "ar_led_cv"]
            return ["up", "down"].flatMap { s in c.map { "\($0)_\(s)" } + g.map { $0.hasPrefix("ar_led") ? "\($0)_\(s)" : "\($0)_\(s)_glint" } }
                + ["ar_switch_up", "ar_switch_down"]
        }
        // Mechanical caps are one rest render each: the press moves them (MechanicalRig)
        let states = id == .mechanical ? ["up"] : ["up", "down"]
        var names = caps.flatMap { c in states.flatMap { s in ["\(c)_\(s)", "\(c)_\(s)_glint"] } }
        switch ThemeSpec.spec(id).mechanism {
        case .typebars: names.append("typebar")
        case .register: names += RegisterParts.names
        case .plate, .panel: break
        }
        return names
    }

    /// Everything a theme may vary between light and dark keyboards.
    ///
    /// Design contract for every theme: never paint an opaque background. iOS draws
    /// the keyboard's glass panel (rounded corners, wallpaper tint, light or dark to
    /// match the app); a theme draws only its objects on top, plus at most a faint
    /// tint, so it sits correctly in every app and both appearances.
    struct Palette {
        let tint: UIColor          // optional wash over the system glass; any tint shows a seam
                                   // against the glass above the view, so themes use .clear
        let leverCore: UIColor
        let leverHighlight: UIColor
        let leverShadow: UIColor
        let barLift: CGFloat       // lightens dark-metal typebars so they read on dark glass
    }

    func palette(dark: Bool) -> Palette {
        dark
            ? Palette(tint: .clear,
                      leverCore: UIColor(white: 0.36, alpha: 1),
                      leverHighlight: UIColor(white: 0.78, alpha: 0.7),
                      leverShadow: UIColor(white: 0, alpha: 0.35),
                      barLift: 0.32)
            : Palette(tint: .clear,
                      leverCore: UIColor(white: 0.12, alpha: 1),
                      leverHighlight: UIColor(white: 0.55, alpha: 0.8),
                      leverShadow: UIColor(white: 0, alpha: 0.12),
                      barLift: 0)
    }

    struct KeyImages {
        let up: UIImage, down: UIImage, glintUp: UIImage, glintDown: UIImage
        /// LED light inside the cap (tinted), for themes with lit keys.
        var litUp: UIImage? = nil, litDown: UIImage? = nil
    }

    private var keyCache: [String: KeyImages] = [:]
    private var legendCache: [String: UIImage] = [:]
    private var barCache: [String: UIImage] = [:]
    private var partCache: [String: UIImage] = [:]

    /// A mechanism part (rail tile, flag, bell…) at `unit` points per Blender unit.
    /// Cached per size; never called on the press path.
    func part(_ name: String, unit: CGFloat, screenScale: CGFloat) -> UIImage? {
        let k = "\(name)-\(Int((unit * 1000).rounded()))-\(screenScale)"
        if let p = partCache[k] { return p }
        guard let src = sources[name] else { return nil }
        let p = resample(src, unit: unit, screenScale: screenScale)
        partCache[k] = p
        return p
    }

    /// Nil when any of the theme's images is missing from the bundle.
    private init?(theme: ThemeID) {
        var s: [String: CGImage] = [:]
        let bundle = Bundle.clackKit
        for n in Self.assetNames(theme) {
            guard let url = bundle.url(forResource: n, withExtension: "png"),
                  let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let img = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
            else { return nil }
            s[n] = img
        }
        self.theme = theme
        sources = s
        ppu = theme == .arcade ? 64 : 120
        insets = UIEdgeInsets(top: 0.8, left: 0.8, bottom: 0.8, right: 0.8)
        // arcade: the plunger drops 0.2 units into its bezel, seen through a 16 degree tilt
        pressDrop = theme == .arcade ? 0.055 : 0.044
        switch theme {
        case .arcade:
            legend = UIColor(red: 0.08, green: 0.07, blue: 0.1, alpha: 1)
            legendCenterY = 0.44
            legendScale = 0.74
        case .typewriter:
            legend = UIColor(red: 0.94, green: 0.91, blue: 0.83, alpha: 1)
            legendCenterY = 0.48
            legendScale = 1
        case .mechanical:
            legend = UIColor(red: 0.22, green: 0.2, blue: 0.17, alpha: 1)
            legendCenterY = 0.35   // the cap top, seen from 32 degrees, sits above the face centre
            legendScale = 0.82
        case .cashRegister:
            // see assets-src/cash_register/render_parts.py: PPU 72, KEY_FRAME, TRAVEL at 34 degrees
            ppu = 72
            insets = UIEdgeInsets(top: 0.3, left: 0.5, bottom: 2.2, right: 0.9)
            pressDrop = 0.65 * sin(34 * .pi / 180)
            legend = UIColor(red: 0.1, green: 0.08, blue: 0.06, alpha: 1)
            legendCenterY = 0.5
            legendScale = 0.86
        }
    }

    /// Resample a source to exactly the pixels it will occupy on screen, decoded.
    func resample(_ cg: CGImage, unit: CGFloat, screenScale: CGFloat) -> UIImage {
        let pxPerUnit = unit * screenScale
        let w = max(1, Int((CGFloat(cg.width) / ppu * pxPerUnit).rounded()))
        let h = max(1, Int((CGFloat(cg.height) / ppu * pxPerUnit).rounded()))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return UIImage(cgImage: cg, scale: ppu / unit, orientation: .up)
        }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return UIImage(cgImage: ctx.makeImage()!, scale: screenScale, orientation: .up)
    }

    /// All four images for a key at this size. Pills use the same images made
    /// resizable: a circle stretched through its centre column is a capsule.
    func keyImages(for spec: KeySpec, row: Int = 0, unit: CGFloat, screenScale: CGFloat) -> KeyImages {
        let shape = spec.shape
        let c = capAsset(for: spec, row: row)
        let key = "\(shape)-\(c)-\(Int((unit * 1000).rounded()))-\(screenScale)"
        if let k = keyCache[key] { return k }
        func img(_ name: String) -> UIImage {
            let i = resample(sources[name]!, unit: unit, screenScale: screenScale)
            // pills, and every square cap, stretch through the face's uniform centre column
            guard shape == .pill || ThemeSpec.spec(theme).keyShape == .square else { return i }
            let total = insets.left + 2 + insets.right
            let left = ((insets.left + 1) / total * i.size.width * i.scale).rounded(.down) / i.scale
            let right = i.size.width - left - 1 / i.scale
            return i.resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: left, bottom: 0, right: right), resizingMode: .stretch)
        }
        let g = glintAsset(c)
        let up = img("\(c)_up"), glintUp = img("\(g)_up_glint")
        var k = KeyImages(up: up, down: sources["\(c)_down"] != nil ? img("\(c)_down") : up,
                          glintUp: glintUp, glintDown: sources["\(g)_down_glint"] != nil ? img("\(g)_down_glint") : glintUp)
        if let led = ledAsset(c) {
            k.litUp = tinted(img("\(led)_up"), ledTint(c))
            k.litDown = tinted(img("\(led)_down"), ledTint(c))
        }
        keyCache[key] = k
        return k
    }

    private var spriteCache: [String: UIImage] = [:]

    /// A theme sprite (rendered at `ppu`) at this unit size. Sources not kept by the renderer
    /// (decorations drawn once per layout) are decoded, resampled and dropped.
    func sprite(_ name: String, unit: CGFloat, screenScale: CGFloat) -> UIImage? {
        let key = "\(name)-\(Int((unit * 1000).rounded()))-\(screenScale)"
        if let i = spriteCache[key] { return i }
        var cg = sources[name]
        if cg == nil, let url = Bundle.clackKit.url(forResource: name, withExtension: "png"),
           let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
            cg = CGImageSourceCreateImageAtIndex(src, 0, nil)
        }
        guard let cg else { return nil }
        let i = resample(cg, unit: unit, screenScale: screenScale)
        spriteCache[key] = i
        return i
    }

    /// A light-only image coloured by the plastic it shines through, with a paler hot core.
    private func tinted(_ i: UIImage, _ tint: UIColor) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = i.scale
        let out = UIGraphicsImageRenderer(size: i.size, format: fmt).image { ctx in
            let r = CGRect(origin: .zero, size: i.size)
            i.draw(in: r)
            tint.setFill()
            ctx.fill(r, blendMode: .sourceAtop)
            i.draw(in: r, blendMode: .normal, alpha: 0.35)
        }
        return out.resizableImage(withCapInsets: i.capInsets, resizingMode: .stretch)
    }

    /// Legend ink for a cap. Arcade: white on the darker plastics, near-black on the light
    /// ones. Register: dark on ivory, ivory on red and black enamel.
    func legendColor(for spec: KeySpec, row: Int = 0) -> UIColor {
        switch theme {
        case .arcade:
            switch capAsset(for: spec, row: row) {
            case "ar_blue", "ar_red": return UIColor(white: 0.98, alpha: 1)
            default: return legend
            }
        case .cashRegister:
            let cap = capAsset(for: spec, row: row)
            return cap == "cr_key_ivory" || cap == "cr_key_aged" ? legend : UIColor(red: 0.93, green: 0.89, blue: 0.78, alpha: 1)
        case .typewriter, .mechanical:
            return legend
        }
    }

    func typebarImage(height: CGFloat, screenScale: CGFloat, lift: CGFloat) -> UIImage {
        let k = "\(Int((height * screenScale).rounded()))-\(lift)"
        if let b = barCache[k] { return b }
        guard let bar = sources["typebar"] else { return UIImage() }
        var b = resample(bar, unit: height / 2.3, screenScale: screenScale)
        if lift > 0 {
            // brighten the metal (keeping its shape and alpha) so it reads on dark glass
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = screenScale
            let base = b
            b = UIGraphicsImageRenderer(size: base.size, format: fmt).image { ctx in
                base.draw(at: .zero)
                UIColor(white: 1, alpha: lift).setFill()
                ctx.fill(CGRect(origin: .zero, size: base.size), blendMode: .sourceAtop)
            }
        }
        barCache[k] = b
        return b
    }

    /// Legend glyph (text or SF Symbol) in key-legend colour with the inlay shadow
    /// baked in, so no layer shadows (and no offscreen passes) are needed.
    func legendImage(text: String?, symbol: String?, pointSize: CGFloat, font: UIFont, screenScale: CGFloat,
                     color: UIColor? = nil) -> UIImage? {
        let legend = color ?? self.legend
        let key = "\(text ?? "")|\(symbol ?? "")|\(Int(pointSize * 10))|\(font.fontName)|\(screenScale)|\(legend.description)"
        if let i = legendCache[key] { return i }
        let shadow = NSShadow()
        // typewriter: legend inlaid under glass; mechanical/arcade: printed ink with a faint lip
        // of light (dark lip under white ink)
        let printed = theme != .typewriter
        var white: CGFloat = 0
        legend.getWhite(&white, alpha: nil)
        let lip = white > 0.5 ? UIColor.black.withAlphaComponent(0.4) : UIColor.white.withAlphaComponent(0.35)
        shadow.shadowColor = printed ? lip : UIColor.black.withAlphaComponent(0.9)
        shadow.shadowOffset = CGSize(width: 0, height: printed ? 0.5 : 0.8)
        shadow.shadowBlurRadius = printed ? 0.3 : 1.0
        var glyph: UIImage?
        var size: CGSize = .zero
        var attr: NSAttributedString?
        if let symbol {
            let cfg = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
            glyph = UIImage(systemName: symbol, withConfiguration: cfg)?.withTintColor(legend, renderingMode: .alwaysOriginal)
            size = glyph?.size ?? .zero
        } else if let text {
            let a = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: legend, .shadow: shadow])
            attr = a
            size = a.size()
        }
        guard size.width > 0 else { return nil }
        let pad: CGFloat = 3
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = screenScale
        let canvas = CGSize(width: ceil(size.width) + pad * 2, height: ceil(size.height) + pad * 2)
        var img = UIGraphicsImageRenderer(size: canvas, format: fmt).image { ctx in
            if let glyph {
                ctx.cgContext.setShadow(offset: shadow.shadowOffset, blur: shadow.shadowBlurRadius,
                                        color: (shadow.shadowColor as? UIColor ?? .black).cgColor)
                glyph.draw(at: CGPoint(x: pad, y: pad))
            } else {
                attr?.draw(at: CGPoint(x: pad, y: pad))
            }
        }
        if theme == .mechanical { img = MechanicalParts.dyeSublimated(img) }
        legendCache[key] = img
        return img
    }
}
