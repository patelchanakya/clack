import ClackKit
import SwiftUI

/// A theme's keys as a live object: pressing them strikes and sounds, nothing is typed.
struct SpecimenView: UIViewRepresentable {
    typealias Key = SpecimenKeysView.Key

    let theme: ThemeID
    let rows: [[Key]]
    var diameter: CGFloat = 26
    var gap: CGFloat = 6
    var rowGap: CGFloat = 5
    var stagger: CGFloat = 0
    var showsBars = true
    var onDark = false
    var muffled = false
    var onStrike: (() -> Void)? = nil
    /// Change it to play one strike (e.g. keys landing after they rise).
    var strikeToken = 0

    final class Coordinator { var token = 0 }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SpecimenKeysView {
        let v = SpecimenKeysView(theme: theme)
        v.rows = rows
        apply(v)
        return v
    }

    func updateUIView(_ v: SpecimenKeysView, context: Context) {
        if v.rows != rows { v.rows = rows }
        apply(v)
        if strikeToken != context.coordinator.token {
            context.coordinator.token = strikeToken
            v.playStrike()
        }
    }

    private func apply(_ v: SpecimenKeysView) {
        v.diameter = diameter
        v.gap = gap
        v.rowGap = rowGap
        v.stagger = stagger
        v.showsBars = showsBars
        v.barLift = onDark ? 0.32 : 0
        v.muffled = muffled
        v.onStrike = onStrike
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SpecimenKeysView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 300, height: uiView.contentHeight)
    }

    /// The rows each theme shows on the shelf.
    static func shelfRows(_ theme: ThemeID) -> [[Key]] {
        let L = { (s: String) in s.map { Key.char(String($0)) } }
        switch theme {
        case .typewriter:
            return [L("qwertyuiop"), L("asdfghjkl"), L("zxcvbnm") + [.delete]]
        case .mechanical, .cashRegister, .arcade:
            return [L("qwertyuiop"), L("asdfghjkl"), [.shift] + L("zxcvbnm") + [.delete]]
        }
    }
}
