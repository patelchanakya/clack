import ClackKit
import SwiftUI

/// First open: a sealed box under a spotlight. Lift the lid and the keys rise into the light;
/// press them before any setup.
struct UnboxScreen: View {
    var next: () -> Void
    private let theme = ThemeID.typewriter
    @State private var open = false
    @State private var keysUp = false
    @State private var lidDrag: CGFloat = 0
    @State private var landed = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { g in
            let boxW = min(g.size.width - 80, 300)
            let boxH = boxW * 900 / 960
            let boxY = g.size.height * 0.56
            ZStack {
                StageBackground()
                Spotlight(strength: open ? 0.5 : 0.42, warm: Color(hex: 0xFFECC8))
                    .frame(height: g.size.height * 0.85)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea()

                // keys sit inside the box; the box body is drawn over them, so they appear
                // above its rim as they rise
                SpecimenView(theme: theme, rows: SpecimenView.shelfRows(theme), diameter: 27, gap: 6, rowGap: 5,
                             stagger: 6, onDark: true, strikeToken: landed)
                    .frame(width: g.size.width, height: 150)
                    // start hidden inside the box; end with the bottom row resting on the front rim
                    .position(x: g.size.width / 2, y: keysUp ? boxY - boxH * 0.27 - 42 : boxY - 8)
                    .opacity(open ? 1 : 0)
                    .allowsHitTesting(keysUp)

                rendered("box_\(theme.rawValue)_body")
                    .resizable().frame(width: boxW, height: boxH)
                    .position(x: g.size.width / 2, y: boxY + (open ? 8 : 0))
                    .allowsHitTesting(false)
                rendered("box_\(theme.rawValue)_lid")
                    .resizable().frame(width: boxW, height: boxH)
                    .rotationEffect(.degrees(open ? -14 : Double(lidDrag) * -0.04), anchor: .init(x: 0.2, y: 0.25))
                    .offset(x: open ? -boxW * 0.55 : 0, y: open ? -boxH * 0.9 : lidDrag)
                    .opacity(open ? 0 : 1)
                    .position(x: g.size.width / 2, y: boxY)
                    .gesture(DragGesture(minimumDistance: 4)
                        .onChanged { v in if !open { lidDrag = min(0, v.translation.height * 0.6) } }
                        .onEnded { v in v.translation.height < -40 ? lift() : withAnimation(.spring) { lidDrag = 0 } })
                    .onTapGesture { lift() }
                    .accessibilityLabel(open ? "" : "Box. Lift the lid")
                    .accessibilityAddTraits(.isButton)

                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: open ? "\(ThemeSpec.spec(theme).catalogueNumber) · \(ThemeSpec.spec(theme).name)" : Brand.name,
                            color: Color(hex: 0x9B9384))
                    Text(open ? "Go on.\nPress a key." : "Something came\nfor you.")
                        .font(Shelf.serif(34)).foregroundStyle(Color(hex: 0xF3EEE4))
                        .contentTransition(.opacity)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 32)
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 40)

                VStack(spacing: 18) {
                    Text(open ? "Real recordings of a 1960s portable." : "Pull the tab to open")
                        .font(Shelf.ui(14)).foregroundStyle(Color(hex: 0x9B9384))
                    ShelfButton(title: open ? "Put it in my keyboard" : "Lift the lid", kind: .cream) {
                        open ? next() : lift()
                    }
                }
                .padding(.horizontal, 24)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 12)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func lift() {
        guard !open else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.7)) {
            open = true
            lidDrag = 0
        }
        // keys rise a beat later and land with one strike
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.72).delay(0.18)) {
            keysUp = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.62) {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            landed += 1
        }
    }
}
