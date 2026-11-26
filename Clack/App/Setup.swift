import SwiftUI
import ClackKit
import UIKit

// MARK: - Palette

enum Ink {
    static let paper = Color(red: 0.96, green: 0.95, blue: 0.92)
    static let ink = Color(red: 0.09, green: 0.09, blue: 0.1)
    static let faded = Color(red: 0.42, green: 0.41, blue: 0.39)
    static let red = Color(red: 0.66, green: 0.1, blue: 0.12)
    static func title(_ size: CGFloat) -> Font { .custom("AmericanTypewriter-Semibold", size: size) }
    static func body(_ size: CGFloat) -> Font { .custom("AmericanTypewriter", size: size) }
}

struct InkButton: View {
    let title: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Ink.paper)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Capsule().fill(Ink.ink))
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
    }
}


