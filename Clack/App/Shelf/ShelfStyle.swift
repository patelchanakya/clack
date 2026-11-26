import ClackKit
import SwiftUI
import UIKit

/// The Shelf's materials: plaster wall, oak, brass, kraft, ink. Neutral on purpose, so
/// every theme's own object carries the personality.
enum Shelf {
    static let plaster = Color(hex: 0xEDE8E0)
    static let plaster2 = Color(hex: 0xE6E0D6)
    static let ink = Color(hex: 0x1A1917)
    static let ink2 = Color(hex: 0x55514B)
    static let ink3 = Color(hex: 0x8A857C)
    static let oak = Color(hex: 0xC79F6E)
    static let oakDark = Color(hex: 0x93693A)
    static let brass = Color(hex: 0xD9BF86)
    static let brassDark = Color(hex: 0xA98A4C)
    static let kraft = Color(hex: 0xC9A678)
    static let red = Color(hex: 0x9D1C1F)
    static let cream = Color(hex: 0xF1EAD8)
    static let stage = Color(hex: 0x1C1A17)
    static let paper = Color(hex: 0xFBF9F4)
    static let green = Color(hex: 0x3F8F4E)

    /// Names and headlines: New York.
    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
    /// Small catalogue labels: SF Mono, tracked out, upper case at the call site.
    static func mono(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
    static func ui(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// A rendered PNG bundled loose in the app (not in an asset catalog).
func rendered(_ name: String) -> Image {
    Image(uiImage: UIImage(named: name) ?? UIImage())
}

// MARK: - Surfaces

/// Plaster wall with a soft wash of light from above and fine grain.
struct PlasterBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xEFEAE2), Shelf.plaster2], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: 0xFFFAF0, opacity: 0.9), .clear], center: .init(x: 0.5, y: -0.1),
                           startRadius: 0, endRadius: 520)
            Grain().blendMode(.multiply).opacity(0.35)
        }
        .ignoresSafeArea()
    }
}

/// Dark stage for the unboxing and sealed boxes.
struct StageBackground: View {
    var body: some View {
        Shelf.stage.ignoresSafeArea()
    }
}

/// Fine paper/plaster grain, generated once.
struct Grain: View {
    private static let image: UIImage = {
        let size = 192
        var rng = SystemRandomNumberGenerator()
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: fmt).image { ctx in
            for y in 0..<size { for x in 0..<size {
                let v = CGFloat(UInt8.random(in: 222...255, using: &rng)) / 255
                UIColor(red: v, green: v * 0.97, blue: v * 0.93, alpha: 1).setFill()
                ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
            } }
        }
    }()

    var body: some View {
        Image(uiImage: Self.image).resizable(resizingMode: .tile).allowsHitTesting(false)
    }
}

/// A lamp above the frame: warm light falling on whatever is below, no hard top edge.
struct Spotlight: View {
    var strength: Double = 0.95
    var warm = Color(hex: 0xFFF4DE)
    var body: some View {
        GeometryReader { g in
            RadialGradient(colors: [warm.opacity(strength), warm.opacity(0)], center: .init(x: 0.5, y: 0),
                           startRadius: 0, endRadius: max(g.size.width, g.size.height) * 0.6)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.35)],
                                     startPoint: .top, endPoint: .bottom))
        }
        .blendMode(.screen)
        .allowsHitTesting(false)
    }
}

/// The oak shelf: the rendered plank stretched across, with the shadow it throws on the wall.
struct Ledge: View {
    var body: some View {
        ZStack(alignment: .top) {
            RadialGradient(colors: [Color(red: 0.24, green: 0.16, blue: 0.08).opacity(0.32), .clear],
                           center: .top, startRadius: 0, endRadius: 200)
                .scaleEffect(x: 1, y: 0.22, anchor: .top)
                .frame(height: 46)
                .offset(y: 14)
            if let img = UIImage(named: "ledge") {
                Image(uiImage: img).resizable().frame(height: 24)
            } else {
                LinearGradient(colors: [Shelf.oak, Shelf.oakDark], startPoint: .top, endPoint: .bottom).frame(height: 18)
            }
        }
        .frame(height: 24, alignment: .top)
        .allowsHitTesting(false)
    }
}

// MARK: - Labels

/// Engraved brass name plate: "NO. 01" over the theme name.
struct BrassPlate: View {
    let number: Int
    let name: String
    var dimmed = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(format: "NO. %02d", number)).font(Shelf.mono(8, weight: .bold)).tracking(1.2).opacity(0.75)
            Text(name).font(Shelf.serif(12, weight: .semibold)).tracking(0.2)
        }
        .foregroundStyle(Color(hex: 0x3B2D12))
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [Shelf.brass, Shelf.brassDark], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(.white.opacity(0.45), lineWidth: 0.5).blendMode(.overlay))
                .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
        )
        .saturation(dimmed ? 0.7 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Number \(number), \(name)")
    }
}

/// Mechanical number wheels.
struct OdometerView: View {
    let value: Int
    var digits = 5
    var body: some View {
        HStack(spacing: 2) {
            let ds = Odometer.digits(value, count: digits)
            ForEach(Array(ds.enumerated()), id: \.offset) { i, d in
                Text("\(d)")
                    .font(Shelf.mono(14, weight: .semibold))
                    .foregroundStyle(i == ds.count - 1 ? Shelf.ink : Shelf.cream)
                    .frame(width: 15, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 2).fill(i == ds.count - 1
                            ? LinearGradient(colors: [Color(hex: 0xBFB8A6), Color(hex: 0xF2ECDC), Color(hex: 0xF2ECDC), Color(hex: 0xBFB8A6)], startPoint: .top, endPoint: .bottom)
                            : LinearGradient(colors: [Color(hex: 0x0E0E0D), Color(hex: 0x2A2926), Color(hex: 0x2A2926), Color(hex: 0x0E0E0D)], startPoint: .top, endPoint: .bottom))
                    )
                    .contentTransition(.numericText(value: Double(d)))
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x1D1C1A))
            .shadow(color: .white.opacity(0.5), radius: 0, y: 1))
        .animation(.snappy, value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) strikes")
    }
}

/// Rubber-stamp text.
struct Stamp: View {
    let text: String
    var color = Shelf.red
    var body: some View {
        Text(text.uppercased())
            .font(Shelf.mono(9, weight: .bold)).tracking(1.4)
            .foregroundStyle(color)
            .padding(.horizontal, 5).padding(.vertical, 3)
            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(color, lineWidth: 1.5))
            .rotationEffect(.degrees(-4))
            .opacity(0.85)
    }
}

struct Chip: View {
    let text: String
    var dot = false
    var body: some View {
        HStack(spacing: 6) {
            if dot {
                Circle().fill(Shelf.green).frame(width: 7, height: 7)
                    .background(Circle().fill(Shelf.green.opacity(0.18)).frame(width: 13, height: 13))
            }
            Text(text).font(Shelf.ui(12, weight: .semibold)).foregroundStyle(Shelf.ink2)
        }
        .padding(.horizontal, 10).frame(height: 26)
        .background(Capsule().fill(Shelf.ink.opacity(0.07)))
    }
}

// MARK: - Buttons

/// Press feedback for every control: a quick physical dip, springing back.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct ShelfButton: View {
    enum Kind { case ink, cream, outline }
    let title: String
    var kind: Kind = .ink
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Shelf.ui(17, weight: .semibold))
                .foregroundStyle(kind == .ink ? Shelf.cream : Shelf.ink)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Capsule().fill(kind == .ink ? Shelf.ink : kind == .cream ? Shelf.cream : .clear))
                .overlay(Capsule().strokeBorder(Shelf.ink.opacity(kind == .outline ? 0.2 : 0), lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

struct Eyebrow: View {
    let text: String
    var color = Shelf.ink3
    var body: some View {
        Text(text.uppercased()).font(Shelf.mono(10, weight: .semibold)).tracking(1.8).foregroundStyle(color)
    }
}
