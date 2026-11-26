import UIKit

/// Every moving or decorative detail of the Cash Register theme, so each can be switched
/// off on its own while judging what earns its place. All on by default.
public struct CashRegisterDetail: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// Display window with flags, rods and coupling shaft.
    public static let window = CashRegisterDetail(rawValue: 1 << 0)
    /// Plunger stems, felt washers and grommets under each key.
    public static let stems = CashRegisterDetail(rawValue: 1 << 1)
    /// Embossed brass rail behind each row.
    public static let keyBank = CashRegisterDetail(rawValue: 1 << 2)
    /// Bell and hammer; the hammer strikes on return.
    public static let bell = CashRegisterDetail(rawValue: 1 << 3)
    /// Crank hub; the arm turns a revolution on space.
    public static let crank = CashRegisterDetail(rawValue: 1 << 4)
    /// Shift stays down while on; caps lock slides a lock dog across it.
    public static let latch = CashRegisterDetail(rawValue: 1 << 5)
    /// Aged ivory variant, worn legends, legends set slightly off true.
    public static let wear = CashRegisterDetail(rawValue: 1 << 6)
    /// The register jolts as the drawer springs on return.
    public static let jolt = CashRegisterDetail(rawValue: 1 << 7)

    public static let all: CashRegisterDetail = [.window, .stems, .keyBank, .bell, .crank, .latch, .wear, .jolt]
    static let names: [String: CashRegisterDetail] = [
        "window": .window, "stems": .stems, "keyBank": .keyBank, "bell": .bell,
        "crank": .crank, "latch": .latch, "wear": .wear, "jolt": .jolt,
    ]

    /// App Group key holding a comma list of details to switch off (debug builds of the
    /// app write it from `-clackCRDetailOff window,bell`).
    public static let offKey = "crDetailOff"

    public static func parse(off: String?) -> CashRegisterDetail {
        var d = CashRegisterDetail.all
        for n in (off ?? "").split(separator: ",") {
            if let f = names[n.trimmingCharacters(in: .whitespaces)] { d.remove(f) }
        }
        return d
    }

    /// Read once per process (the keyboard extension is relaunched often).
    public static let current = parse(off: SetupStatus.shared?.string(forKey: offKey))
}

/// Mechanism part images, rendered by assets-src/cash_register/render_parts.py.
enum RegisterParts {
    static let names = ["cr_stem", "cr_rail_tile", "cr_rail_boss", "cr_latch",
                        "cr_window_front", "cr_window_back", "cr_window_glass_glint",
                        "cr_window_end_l", "cr_window_end_r", "cr_flag", "cr_rod", "cr_shaft",
                        "cr_bell", "cr_hammer", "cr_crank_hub", "cr_crank_arm"]

    // Framing of each render in units (screen x0, x1, up u0, u1); keep in sync with the script.
    static let stem = (x0: -0.45, x1: 0.65, u0: -1.85, u1: -0.25)
    static let boss = (x0: -0.6, x1: 0.9, u0: -1.4, u1: 1.3)
    static let latch = (x0: -0.75, x1: 0.95, u0: -0.5, u1: 0.4)
    static let windowHalf: CGFloat = 1.235
    static let openingHalf: CGFloat = 0.765
    static let windowEnd = (x0: -0.5, x1: 0.6, u0: -1.35, u1: 1.35)
    static let flag = (x0: -0.85, x1: 1.0, u0: -2.3, u1: 0.8)
    static let rod = (x0: -0.16, x1: 0.24, u0: -0.9, u1: 0.9)
    static let shaft = (u0: -0.24, u1: 0.2)
    static let square: CGFloat = 1.15        // bell, crank hub and arm: ±1.15 around the axis
    static let hammer: CGFloat = 0.85        // ±0.85 around the pivot
    /// Hammer pivot relative to the bell's centre (units, screen-up positive).
    static let hammerPivot = CGPoint(x: 1.21, y: -0.62)

    /// Rail band per row, relative to the row's key centre (screen-down positive).
    static let railTop: CGFloat = -0.8
    static let railBottom: CGFloat = 1.59
    /// Plunger grommets sit this far below each key centre.
    static let grommetDrop: CGFloat = 1.29
}

/// What stands behind a cash register's keys: the display window with its flags, the
/// bell and crank at either end, the brass key-bank rails, the caps-lock dog. Built once
/// per layout; on a key press it only adds Core Animation animations.
final class RegisterMechanismView: UIView {
    struct Geometry {
        let side, cell, unit, firstRowY, pitch: CGFloat
        let rows: Int
    }

    private let detail = CashRegisterDetail.current
    private var rails: [UIImageView] = []
    private var bosses: [UIImageView] = []
    private let windowBack = UIImageView()
    private let flagClip = UIView()
    private let glass = UIImageView()
    private let windowFront = UIImageView()
    private let endL = UIImageView(), endR = UIImageView()
    private let shaft = UIImageView()
    private var rods: [UIImageView] = []
    private var flags: [(view: UIImageView, legend: UIImageView)] = []
    private let bell = UIImageView(), hammer = UIImageView()
    private let crankHub = UIImageView(), crankArm = UIImageView()
    private let latchDog = UIImageView()

    private var geo: Geometry?
    private var flagXs: [CGFloat] = []
    private var flagUpY: CGFloat = 0, flagDownY: CGFloat = 0
    private var rodRestY: CGFloat = 0
    private var upFlag: Int?
    private var latchRest: CGPoint = .zero
    private var latchLocked = false
    static let flagCount = 8

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        for _ in 0..<Self.flagCount {
            rods.append(UIImageView())
            let f = UIImageView(), l = UIImageView()
            l.contentMode = .center
            f.addSubview(l)
            flags.append((f, l))
        }
        // back to front
        rods.forEach(addSubview)
        addSubview(shaft)
        addSubview(windowBack)
        flagClip.clipsToBounds = true
        flags.forEach { flagClip.addSubview($0.view) }
        addSubview(flagClip)
        addSubview(glass)
        addSubview(windowFront)
        [endL, endR, bell, hammer, crankHub, crankArm].forEach(addSubview)
        glass.alpha = 0.55
    }

    required init?(coder: NSCoder) { fatalError() }

    private func frame(_ v: UIImageView, _ img: UIImage?, originX: CGFloat, originY: CGFloat) {
        v.image = img
        v.frame = CGRect(origin: CGPoint(x: originX, y: originY), size: img?.size ?? .zero)
    }

    /// Lay every part out for this keyboard size. `rowCenters` are the key rows' centre y.
    func layout(renderer r: KeyRenderer, geometry g: Geometry, width W: CGFloat, screenScale s: CGFloat) {
        geo = g
        let u = g.unit
        func img(_ n: String) -> UIImage? { r.part(n, unit: u, screenScale: s) }
        func tiled(_ n: String) -> UIImage? { img(n)?.resizableImage(withCapInsets: .zero, resizingMode: .tile) }

        // key-bank rails: a tiled band per row, an end boss at each end
        let showRails = detail.contains(.keyBank)
        while rails.count < g.rows {
            let rail = UIImageView(), b1 = UIImageView(), b2 = UIImageView()
            rails.append(rail); bosses += [b1, b2]
            addSubview(rail); addSubview(b1); addSubview(b2)
        }
        let railImg = tiled("cr_rail_tile")
        let bossImg = img("cr_rail_boss")
        let rx0 = g.side + 1, rx1 = W - g.side - 1
        for (i, rail) in rails.enumerated() {
            let cy = g.firstRowY + CGFloat(i) * g.pitch
            let h = railImg?.size.height ?? 0
            rail.image = railImg
            rail.frame = CGRect(x: rx0, y: cy + RegisterParts.railTop * u, width: rx1 - rx0, height: h)
            let bcy = cy + (RegisterParts.railTop + RegisterParts.railBottom) / 2 * u
            let pb = RegisterParts.boss
            for (j, bx) in [rx0 + 0.39 * u, rx1 - 0.39 * u].enumerated() {
                frame(bosses[i * 2 + j], bossImg, originX: bx + CGFloat(pb.x0) * u, originY: bcy - CGFloat(pb.u1) * u)
            }
            let hidden = !showRails || i >= g.rows
            rail.isHidden = hidden
            bosses[i * 2].isHidden = hidden
            bosses[i * 2 + 1].isHidden = hidden
        }

        // display window between the bell (left) and crank (right) columns
        let showWindow = detail.contains(.window)
        let winCY = 3 + RegisterParts.windowHalf * u
        let xl = g.side + g.cell, xr = W - g.side - g.cell
        let band = CGRect(x: xl, y: winCY - RegisterParts.windowHalf * u, width: xr - xl, height: 2 * RegisterParts.windowHalf * u)
        let front = tiled("cr_window_front"), back = tiled("cr_window_back"), gl = tiled("cr_window_glass_glint")
        windowFront.image = front
        windowFront.frame = CGRect(x: band.minX, y: band.minY, width: band.width, height: front?.size.height ?? 0)
        windowBack.image = back
        windowBack.frame = windowFront.frame
        glass.image = gl
        glass.frame = windowFront.frame
        flagClip.frame = CGRect(x: band.minX, y: winCY - RegisterParts.openingHalf * u,
                                width: band.width, height: 2 * RegisterParts.openingHalf * u)
        let pe = RegisterParts.windowEnd
        frame(endL, img("cr_window_end_l"), originX: xl + CGFloat(pe.x0) * u, originY: winCY - CGFloat(pe.u1) * u)
        frame(endR, img("cr_window_end_r"), originX: xr + CGFloat(pe.x0) * u, originY: winCY - CGFloat(pe.u1) * u)

        // flags at the centres of columns 1...8; tab centre sits in the opening when up
        let pf = RegisterParts.flag
        let flagImg = img("cr_flag")
        flagXs = (1...Self.flagCount).map { g.side + g.cell * (CGFloat($0) + 0.5) }
        flagUpY = winCY - CGFloat(pf.u1) * u - flagClip.frame.minY
        flagDownY = flagUpY + 1.2 * u
        for (i, f) in flags.enumerated() {
            f.view.layer.removeAllAnimations()
            frame(f.view, flagImg, originX: flagXs[i] - band.minX + CGFloat(pf.x0) * u, originY: flagDownY)
            f.legend.center = CGPoint(x: -CGFloat(pf.x0) * u, y: CGFloat(pf.u1) * u)
        }
        upFlag = nil

        // rods below the sill (collar visible in the gap), coupling shaft across them
        let pr = RegisterParts.rod
        let rodImg = img("cr_rod")
        rodRestY = band.maxY - 0.3 * u
        for (i, rod) in rods.enumerated() {
            rod.layer.removeAllAnimations()
            frame(rod, rodImg, originX: flagXs[i] + CGFloat(pr.x0) * u, originY: rodRestY)
        }
        let sh = tiled("cr_shaft")
        let railTop = g.firstRowY + RegisterParts.railTop * u
        shaft.image = sh
        shaft.frame = CGRect(x: g.side, y: railTop - 0.12 * u + CGFloat(RegisterParts.shaft.u0) * u,
                             width: W - 2 * g.side, height: sh?.size.height ?? 0)
        for v in [windowBack, flagClip, glass, windowFront, endL, endR, shaft] as [UIView] { v.isHidden = !showWindow }
        rods.forEach { $0.isHidden = !showWindow }

        // bell at the left end, crank at the right
        let bellC = CGPoint(x: xl - 1.29 * u, y: winCY)
        let sq = RegisterParts.square
        frame(bell, img("cr_bell"), originX: bellC.x - sq * u, originY: bellC.y - sq * u)
        let hp = RegisterParts.hammerPivot
        let hm = RegisterParts.hammer
        hammer.layer.removeAllAnimations()
        hammer.transform = .identity
        frame(hammer, img("cr_hammer"), originX: bellC.x + (hp.x - hm) * u, originY: bellC.y - (hp.y + hm) * u)
        bell.isHidden = !detail.contains(.bell)
        hammer.isHidden = bell.isHidden
        let crankC = CGPoint(x: W - bellC.x, y: winCY)
        frame(crankHub, img("cr_crank_hub"), originX: crankC.x - sq * u, originY: crankC.y - sq * u)
        crankArm.layer.removeAllAnimations()
        crankArm.transform = .identity
        frame(crankArm, img("cr_crank_arm"), originX: crankC.x - sq * u, originY: crankC.y - sq * u)
        crankHub.isHidden = !detail.contains(.crank)
        crankArm.isHidden = crankHub.isHidden

        if latchDog.superview == nil { addSubview(latchDog) }
        latchDog.image = img("cr_latch")
        latchDog.bounds = CGRect(origin: .zero, size: latchDog.image?.size ?? .zero)
    }

    /// Where the caps-lock dog rests: beside the shift key's left plunger. Nil hides it.
    func placeLatch(shiftFace: CGRect?) {
        guard let g = geo, let f = shiftFace, detail.contains(.latch) else { latchDog.isHidden = true; return }
        let u = g.unit
        let pl = RegisterParts.latch
        // image centre relative to its axis origin
        let cx = CGFloat(pl.x0 + pl.x1) / 2 * u, cy = -CGFloat(pl.u0 + pl.u1) / 2 * u
        latchRest = CGPoint(x: f.minX + 0.5 * f.height + 0.95 * u + cx, y: f.midY + RegisterParts.grommetDrop * u + cy)
        latchDog.isHidden = false
        latchDog.layer.removeAllAnimations()
        latchDog.center = latchLocked ? CGPoint(x: latchRest.x - 0.7 * u, y: latchRest.y) : latchRest
    }

    func setLocked(_ locked: Bool) {
        guard locked != latchLocked, let g = geo else { return }
        latchLocked = locked
        guard !latchDog.isHidden else { return }
        let to = locked ? CGPoint(x: latchRest.x - 0.7 * g.unit, y: latchRest.y) : latchRest
        UIView.animate(withDuration: 0.12, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
            self.latchDog.center = to
        }
    }

    // MARK: strikes

    /// The press path: only adds animations and swaps one legend image reference.
    func strike(_ key: KeyView) {
        guard let g = geo else { return }
        switch key.spec.kind {
        case .char:
            guard detail.contains(.window) else { return }
            let x = (key.faceFrame.midX - g.side) / g.cell - 0.5
            let i = max(0, min(Self.flagCount - 1, Int(x.rounded()) - 1))
            pop(i, legend: key.legendImage)
        case .space:
            dropAll()
            turnCrank()
        case .delete:
            dropAll()
        case .ret:
            dropAll()
            ringBell()
        default:
            break
        }
    }

    private func pop(_ i: Int, legend: UIImage?) {
        if let up = upFlag, up != i { drop(up) }
        let f = flags[i]
        f.legend.image = legend
        f.legend.bounds = CGRect(origin: .zero, size: legend?.size ?? .zero)
        let layer = f.view.layer
        let fromY = layer.presentation()?.position.y ?? layer.position.y
        let toY = flagUpY + f.view.bounds.height / 2
        layer.position.y = toY
        let a = CASpringAnimation(keyPath: "position.y")
        a.fromValue = fromY
        a.toValue = toY
        a.mass = 0.6
        a.stiffness = 900
        a.damping = 14
        a.initialVelocity = upFlag == i ? 0 : -6
        a.duration = a.settlingDuration
        layer.add(a, forKey: "flag")
        upFlag = i
        rod(i, up: true)
    }

    private func drop(_ i: Int) {
        let layer = flags[i].view.layer
        let fromY = layer.presentation()?.position.y ?? layer.position.y
        let toY = flagDownY + flags[i].view.bounds.height / 2
        layer.position.y = toY
        // falls under gravity, knocks the stop, settles
        let a = CAKeyframeAnimation(keyPath: "position.y")
        let bounce = (toY - fromY) * 0.08
        a.values = [fromY, toY, toY - bounce, toY]
        a.keyTimes = [0, 0.62, 0.8, 1]
        a.timingFunctions = [CAMediaTimingFunction(name: .easeIn), CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)]
        a.duration = 0.16
        layer.add(a, forKey: "flag")
        if upFlag == i { upFlag = nil }
        rod(i, up: false)
    }

    private func dropAll() {
        guard detail.contains(.window), let up = upFlag else { return }
        drop(up)
    }

    private func rod(_ i: Int, up: Bool) {
        guard let g = geo else { return }
        let layer = rods[i].layer
        let fromY = layer.presentation()?.position.y ?? layer.position.y
        let toY = rodRestY + rods[i].bounds.height / 2 - (up ? 0.28 * g.unit : 0)
        layer.position.y = toY
        let a = CABasicAnimation(keyPath: "position.y")
        a.fromValue = fromY
        a.toValue = toY
        a.duration = up ? 0.05 : 0.12
        layer.add(a, forKey: "rod")
    }

    private func turnCrank() {
        guard detail.contains(.crank), !crankArm.isHidden else { return }
        let a = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        // a quick wind with a check at the end, as the pawl drops into its notch
        a.values = [0, 2 * CGFloat.pi + 0.12, 2 * CGFloat.pi]
        a.keyTimes = [0, 0.82, 1]
        a.timingFunctions = [CAMediaTimingFunction(controlPoints: 0.3, 0, 0.35, 1), CAMediaTimingFunction(name: .easeOut)]
        a.duration = 0.42
        crankArm.layer.add(a, forKey: "crank")
    }

    private func ringBell() {
        guard detail.contains(.bell), !hammer.isHidden else { return }
        let a = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        // wind back, strike the rim, rebound off it, settle on the spring
        a.values = [0, 0.55, -0.22, 0.08, 0]
        a.keyTimes = [0, 0.3, 0.42, 0.7, 1]
        a.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn),
                             CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        a.duration = 0.3
        hammer.layer.add(a, forKey: "bell")
    }
}
