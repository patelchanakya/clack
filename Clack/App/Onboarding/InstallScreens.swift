import ClackKit
import SwiftUI
import UIKit

/// The whole first-run flow: unbox → two switches → switch to it → the Shelf.
struct OnboardingFlow: View {
    enum Step { case unbox, enable, switchTo }
    @State private var step: Step = .unbox
    var finish: () -> Void

    var body: some View {
        ZStack {
            switch step {
            case .unbox:
                UnboxScreen { go(.enable) }
                    .transition(.opacity)
            case .enable:
                EnableScreen { go(.switchTo) }
                    .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
            case .switchTo:
                SwitchScreen(finish: finish)
                    .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
            }
        }
    }

    private func go(_ s: Step) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { step = s }
    }
}

func openSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
}

// MARK: - Two switches

struct EnableScreen: View {
    var next: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var added = SetupStatus.keyboardAdded
    @State private var full = SetupStatus.fullAccessConfirmed
    @State private var openedSettings = false

    var body: some View {
        ZStack {
            PlasterBackground()
            VStack(alignment: .leading, spacing: 0) {
                Eyebrow(text: "Install · 1 of 2")
                Text("Two switches.").font(Shelf.serif(34)).foregroundStyle(Shelf.ink).padding(.top, 12)
                Text("Apple has you turn keyboards on yourself. Ten seconds, then \(Brand.name) works in every app.")
                    .font(Shelf.ui(16)).foregroundStyle(Shelf.ink2).padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 0) {
                    SwitchRow(number: 1, title: Brand.name, detail: "Settings › Keyboards", on: added)
                    Divider().padding(.leading, 56)
                    SwitchRow(number: 2, title: "Allow Full Access", detail: "For sound and haptics", on: full, highlight: added && !full)
                }
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: 0xFBF8F2))
                    .shadow(color: Color(red: 0.24, green: 0.16, blue: 0.08).opacity(0.18), radius: 20, y: 14))
                .padding(.top, 32)

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock").font(.system(size: 12, weight: .semibold)).foregroundStyle(Shelf.ink3).padding(.top, 2)
                    Text("\(Brand.name) never stores or sends what you type. Full Access only lets the keys make sound.")
                        .font(Shelf.ui(13)).foregroundStyle(Shelf.ink2).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 20)

                Spacer(minLength: 16)
                ShelfButton(title: openedSettings && !added ? "Open Settings again" : "Open Settings") {
                    openedSettings = true
                    openSettings()
                }
                if added {
                    Button("Continue", action: next)
                        .font(Shelf.ui(16, weight: .semibold)).foregroundStyle(Shelf.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .buttonStyle(PressStyle())
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 40)
            .padding(.bottom, 12)
        }
        .onChange(of: phase) { _, p in
            guard p == .active else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                added = SetupStatus.keyboardAdded
                full = SetupStatus.fullAccessConfirmed
            }
            if added && openedSettings {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { next() }
            }
        }
    }
}

struct SwitchRow: View {
    let number: Int
    let title: String
    let detail: String
    let on: Bool
    var highlight = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(on ? Shelf.ink : .clear)
                Circle().strokeBorder(Shelf.ink, lineWidth: 1.5)
                if on {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Shelf.cream)
                } else {
                    Text("\(number)").font(Shelf.ui(13, weight: .semibold)).foregroundStyle(Shelf.ink)
                }
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Shelf.ui(16, weight: .semibold)).foregroundStyle(Shelf.ink)
                Text(detail).font(Shelf.ui(13)).foregroundStyle(Shelf.ink3)
            }
            Spacer()
            Capsule().fill(on ? Color(hex: 0x34C759) : Color(hex: 0xE3E1DC))
                .frame(width: 51, height: 31)
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle().fill(.white).frame(width: 27, height: 27).padding(2).shadow(color: .black.opacity(0.2), radius: 2, y: 2)
                }
                .overlay(Capsule().strokeBorder(Shelf.red.opacity(highlight ? 0.3 : 0), lineWidth: 3).padding(-3))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityValue(on ? "On" : "Off")
    }
}

// MARK: - Switch to it

struct SwitchScreen: View {
    var finish: () -> Void
    @State private var onClack = false

    var body: some View {
        ZStack {
            PlasterBackground()
            VStack(alignment: .leading, spacing: 0) {
                Eyebrow(text: "Install · 2 of 2")
                Text(onClack ? "There it is." : "Now switch to it.")
                    .font(Shelf.serif(34)).foregroundStyle(Shelf.ink).padding(.top, 12)
                    .contentTransition(.opacity)
                (Text("Tap ") + Text(Image(systemName: "globe")) + Text(" under the keyboard until \(Brand.name) shows up. Hold it to pick from a list."))
                    .font(Shelf.ui(16)).foregroundStyle(Shelf.ink2).padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)
                SystemKeyboardField(onClack: $onClack)
                    .frame(height: 52)
                    .padding(.horizontal, 16)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Shelf.paper))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Shelf.ink.opacity(0.08)))
                    .padding(.top, 24)
                Spacer()
            }
            .padding(.horizontal, 28)
            .padding(.top, 40)
        }
        .onChange(of: onClack) { _, v in
            guard v else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { finish() }
        }
    }
}

/// A plain text field using whichever keyboard the system picks, so we can see the
/// moment the person switches to Clack.
struct SystemKeyboardField: UIViewRepresentable {
    @Binding var onClack: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let tf = UITextField()
        tf.placeholder = "Try it here"
        tf.font = .systemFont(ofSize: 18)
        tf.autocorrectionType = .no
        context.coordinator.field = tf
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.modeChanged),
                                               name: UITextInputMode.currentInputModeDidChangeNotification, object: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            tf.becomeFirstResponder()
            context.coordinator.modeChanged()
        }
        return tf
    }

    func updateUIView(_ uiView: UITextField, context: Context) {}

    final class Coordinator: NSObject {
        let parent: SystemKeyboardField
        weak var field: UITextField?
        init(_ p: SystemKeyboardField) { parent = p }
        @objc func modeChanged() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let f = self.field else { return }
                if SetupStatus.isClack(f.textInputMode) { self.parent.onClack = true }
            }
        }
    }
}
