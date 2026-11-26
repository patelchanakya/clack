import ClackKit
import SwiftUI

/// A sheet of Paper to type on with the real keyboard. (Export comes in a later step.)
struct PaperScreen: View {
    let theme: ThemeID
    let pro: Bool
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: 0xD9D4CB).ignoresSafeArea()
            Button { dismiss() } label: { Image(systemName: "xmark").padding(12) }
        }
    }
}
