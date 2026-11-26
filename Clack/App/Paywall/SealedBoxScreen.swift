import ClackKit
import SwiftUI

/// A sealed box brought forward: hear it through the cardboard, then break the seal.
/// The offer itself is a Superwall surface presented from `Purchases`.
struct SealedBoxScreen: View {
    let theme: ThemeID
    let model: ShelfModel
    @Environment(\.dismiss) private var dismiss
    @State private var listening = false
    @State private var opened = false
    @State private var strikes = 0

    private var spec: ThemeSpec { ThemeSpec.spec(theme) }

    var body: some View {
        GeometryReader { g in
            ZStack {
                StageBackground()
                Spotlight(strength: 0.42, warm: Color(hex: 0xFFECC8))
                    .frame(height: g.size.height * 0.7).frame(maxHeight: .infinity, alignment: .top).ignoresSafeArea()

                VStack(spacing: 0) {
                    ZStack {
                        // the keys are in the box: heard muffled until the seal breaks
                        SpecimenView(theme: theme, rows: SpecimenView.shelfRows(theme), diameter: 22, gap: 4, rowGap: 4,
                                     onDark: true, muffled: !opened, strikeToken: strikes)
                            .frame(height: 100)
                            .opacity(opened ? 1 : 0)
                            .offset(y: opened ? -120 : 0)
                            .allowsHitTesting(opened)
                        SealedBox(theme: theme, width: min(g.size.width - 120, 260), lidLift: opened ? 320 : 0)
                            .opacity(1)
                            .scaleEffect(listening ? 1.015 : 1)
                    }
                    .padding(.top, 70)

                    if !opened {
                        Button { hear() } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "play.fill").font(.system(size: 10)).foregroundStyle(Shelf.ink)
                                    .frame(width: 28, height: 28).background(Circle().fill(Shelf.cream))
                                Text("Hear it through the box").font(Shelf.ui(14, weight: .semibold)).foregroundStyle(Color(hex: 0xF3EEE4))
                            }
                            .padding(.leading, 5).padding(.trailing, 16).frame(height: 38)
                            .background(Capsule().fill(.white.opacity(0.08)))
                        }
                        .buttonStyle(PressStyle())
                        .padding(.top, 14)
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        Eyebrow(text: "\(Brand.name) Pro", color: Color(hex: 0x9B9384))
                        Text(opened ? "It's yours." : "Open every box\non the shelf.")
                            .font(Shelf.serif(32)).foregroundStyle(Color(hex: 0xF3EEE4)).padding(.top, 12)
                            .contentTransition(.opacity)
                        if !opened {
                            VStack(alignment: .leading, spacing: 12) {
                                bullet("Every keyboard on the shelf today")
                                bullet("New keyboards as they leave the workshop")
                                bullet("Send pages with sound, without the stamp")
                            }
                            .padding(.top, 20)
                        } else {
                            Text("\(spec.catalogueNumber) \(spec.name) is on your shelf. Press a key.")
                                .font(Shelf.ui(15)).foregroundStyle(Color(hex: 0xCFC8BA)).padding(.top, 12)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 28)
                    .padding(.top, 28)

                    Spacer()
                    ShelfButton(title: opened ? "Put it in my keyboard" : "Break the seal", kind: .cream) {
                        opened ? useIt() : breakSeal()
                    }
                    .padding(.horizontal, 24)
                    if !opened {
                        Button("Restore purchases") { Purchases.shared.restore() }
                            .font(Shelf.ui(12)).foregroundStyle(Color(hex: 0x8D8678))
                            .frame(minHeight: 36)
                    }
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: 0xF3EEE4))
                    .frame(width: 36, height: 36).background(Circle().fill(.white.opacity(0.1)))
            }
            .buttonStyle(PressStyle())
            .padding(.trailing, 20).padding(.top, 8)
            .accessibilityLabel("Close")
        }
        .preferredColorScheme(.dark)
        .onChange(of: model.pro) { _, pro in if pro { celebrate() } }
    }

    private func bullet(_ s: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "diamond.fill").font(.system(size: 8)).foregroundStyle(Shelf.brass)
            Text(s).font(Shelf.ui(15)).foregroundStyle(Color(hex: 0xCFC8BA))
        }
    }

    /// Five muffled strikes, the box trembling a little with each.
    private func hear() {
        for i in 0..<5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.14 + Double.random(in: 0...0.04)) {
                strikes += 1
                withAnimation(.spring(response: 0.08, dampingFraction: 0.4)) { listening = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { withAnimation(.spring(response: 0.12)) { listening = false } }
            }
        }
    }

    private func breakSeal() {
        Purchases.shared.presentPaywall(for: theme)
    }

    private func celebrate() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(response: 0.6, dampingFraction: 0.75)) { opened = true }
    }

    private func useIt() {
        model.choose(theme)
        dismiss()
    }
}
