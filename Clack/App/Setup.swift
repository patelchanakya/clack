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

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Flow

struct SetupFlow: View {
    enum Step { case tryIt, enable, switchTo, done }
    @State private var step: Step = .tryIt
    var finish: () -> Void

    var body: some View {
        ZStack {
            Ink.paper.ignoresSafeArea()
            switch step {
            case .tryIt:
                TryItScreen(headline: "Go on. Type something.",
                            cta: "Use Clack in every app") { go(.enable) }
                    .transition(.opacity)
            case .enable:
                EnableStep { go(.switchTo) }
                    .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
            case .switchTo:
                SwitchStep { go(.done) }
                    .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
            case .done:
                DoneStep(finish: finish)
                    .transition(.opacity)
            }
        }
    }

    private func go(_ s: Step) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { step = s }
    }
}

// MARK: - Step 2: two switches

struct EnableStep: View {
    var next: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var added = SetupStatus.keyboardAdded
    @State private var openedSettings = false
    @State private var full = SetupStatus.fullAccessConfirmed

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Two switches.")
                .font(Ink.title(34))
                .foregroundStyle(Ink.ink)
                .padding(.top, 24)
            Text("Apple has you turn keyboards on yourself. Ten seconds, and Clack works everywhere.")
                .font(Ink.body(16))
                .foregroundStyle(Ink.faded)
                .padding(.top, 8)

            SettingsDemo()
                .padding(.top, 28)
                .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 14) {
                StepRow(n: 1, text: "Keyboards › turn on **Clack**", done: added)
                StepRow(n: 2, text: "Turn on **Allow Full Access** for the sound", done: full)
            }
            .padding(.top, 28)

            Spacer(minLength: 16)

            Text("Full Access is only used for sound and haptics. Clack never stores or sends what you type.")
                .font(.system(size: 12))
                .foregroundStyle(Ink.faded)
                .padding(.bottom, 12)

            InkButton(title: openedSettings && !added ? "Open Settings again" : "Open Settings") {
                openedSettings = true
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            if added {
                Button("Continue") { next() }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Ink.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .onChange(of: phase) { _, p in
            guard p == .active else { return }
            added = SetupStatus.keyboardAdded
            full = SetupStatus.fullAccessConfirmed
            if added && openedSettings {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { next() }
            }
        }
    }
}

struct StepRow: View {
    let n: Int
    let text: LocalizedStringKey
    let done: Bool
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(done ? Ink.ink : .clear)
                Circle().strokeBorder(Ink.ink, lineWidth: 1.5)
                if done {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Ink.paper)
                } else {
                    Text("\(n)").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.ink)
                }
            }
            .frame(width: 26, height: 26)
            Text(text).font(.system(size: 16)).foregroundStyle(Ink.ink)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: done)
    }
}

// MARK: - Looping Settings demo

/// A miniature of the Settings screens, playing the two taps on a loop.
struct SettingsDemo: View {
    @State private var page = 0          // 0 = Clack's settings page, 1 = Keyboards page
    @State private var tapKeyboards = false
    @State private var clackOn = false
    @State private var fullOn = false
    @State private var fingerAt: CGPoint? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(white: 0.95))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.black.opacity(0.08)))
                .shadow(color: .black.opacity(0.08), radius: 18, y: 8)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    if page == 1 { Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)) }
                    Text(page == 0 ? "Clack" : "Keyboards").font(.system(size: 17, weight: .bold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 6)

                VStack(spacing: 0) {
                    if page == 0 {
                        demoRow(icon: "keyboard", title: "Keyboards", trailing: AnyView(Image(systemName: "chevron.right").foregroundStyle(.secondary)), highlight: tapKeyboards)
                        Divider().padding(.leading, 44)
                        demoRow(icon: "bell", title: "Notifications", trailing: AnyView(Image(systemName: "chevron.right").foregroundStyle(.secondary)), highlight: false)
                    } else {
                        demoRow(icon: nil, title: "Clack", trailing: AnyView(Toggle("", isOn: .constant(clackOn)).labelsHidden().tint(.green)), highlight: false)
                        Divider().padding(.leading, 16)
                        demoRow(icon: nil, title: "Allow Full Access", trailing: AnyView(Toggle("", isOn: .constant(fullOn)).labelsHidden().tint(.green)), highlight: false)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                .transition(.push(from: .trailing))
                .id(page)
            }
            .padding(16)
            .allowsHitTesting(false)

            if let p = fingerAt {
                Circle()
                    .fill(Color.black.opacity(0.18))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2))
                    .frame(width: 34, height: 34)
                    .position(p)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 300, height: 170)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .task { await loop() }
        .accessibilityLabel("Animation: in Settings, open Keyboards, turn on Clack, then turn on Allow Full Access.")
    }

    private func demoRow(icon: String?, title: String, trailing: AnyView, highlight: Bool) -> some View {
        HStack(spacing: 12) {
            if let icon {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.gray)
                    .frame(width: 28, height: 28)
                    .overlay(Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white))
            }
            Text(title).font(.system(size: 16)).foregroundStyle(.black)
            Spacer()
            trailing
        }
        .padding(.horizontal, 14)
        .frame(height: 50)
        .background(highlight ? Color.black.opacity(0.08) : .clear)
    }

    @MainActor
    private func loop() async {
        func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
        while !Task.isCancelled {
            page = 0; clackOn = false; fullOn = false; tapKeyboards = false; fingerAt = nil
            await wait(0.8)
            withAnimation(.spring(response: 0.35)) { fingerAt = CGPoint(x: 150, y: 70) }
            await wait(0.35)
            withAnimation(.easeOut(duration: 0.15)) { tapKeyboards = true }
            await wait(0.25)
            withAnimation(.easeOut(duration: 0.2)) { fingerAt = nil }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { page = 1 }
            await wait(0.8)
            withAnimation(.spring(response: 0.35)) { fingerAt = CGPoint(x: 252, y: 70) }
            await wait(0.35)
            withAnimation(.spring(response: 0.3)) { clackOn = true }
            await wait(0.4)
            withAnimation(.spring(response: 0.35)) { fingerAt = CGPoint(x: 252, y: 121) }
            await wait(0.4)
            withAnimation(.spring(response: 0.3)) { fullOn = true }
            await wait(0.3)
            withAnimation(.easeOut(duration: 0.2)) { fingerAt = nil }
            await wait(1.8)
        }
    }
}

// MARK: - Step 3: switch to it

struct SwitchStep: View {
    var next: () -> Void
    @State private var onClack = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Now switch to it.")
                .font(Ink.title(34))
                .foregroundStyle(Ink.ink)
                .padding(.top, 24)
            (Text("Tap ") + Text(Image(systemName: "globe")) + Text(" under the keyboard until the typewriter shows up. Hold it to pick from a list."))
                .font(Ink.body(16))
                .foregroundStyle(Ink.faded)
                .padding(.top, 8)
            SystemKeyboardField(onClack: $onClack)
                .frame(height: 52)
                .padding(.horizontal, 16)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.black.opacity(0.08)))
                .padding(.top, 24)
            Spacer()
        }
        .padding(.horizontal, 24)
        .onChange(of: onClack) { _, v in
            if v { DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { next() } }
        }
    }
}

/// A plain text field using whichever keyboard the system picks, so we can see
/// the moment the user switches to Clack.
struct SystemKeyboardField: UIViewRepresentable {
    @Binding var onClack: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let tf = UITextField()
        tf.placeholder = "Try it here"
        tf.font = UIFont(name: "AmericanTypewriter", size: 18)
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

// MARK: - Step 4: done

struct DoneStep: View {
    var finish: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var sound = SetupStatus.fullAccessConfirmed
    @State private var stamp = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                Circle().fill(Ink.ink).frame(width: 96, height: 96)
                Image(systemName: "checkmark").font(.system(size: 40, weight: .bold)).foregroundStyle(Ink.paper)
            }
            .scaleEffect(stamp ? 1 : 1.6)
            .opacity(stamp ? 1 : 0)
            Text("You're set.")
                .font(Ink.title(34))
                .foregroundStyle(Ink.ink)
                .padding(.top, 28)
            Text("Clack now works in every app.")
                .font(Ink.body(17))
                .foregroundStyle(Ink.faded)
                .padding(.top, 8)
            if !sound {
                VStack(spacing: 10) {
                    Text("Sound is off. Turn on **Allow Full Access** to hear the keys.")
                        .font(.system(size: 14))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Ink.ink)
                    Button("Turn on sound") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Ink.red)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white))
                .padding(.top, 28)
                .padding(.horizontal, 24)
            }
            Spacer()
            InkButton(title: "Start typing", action: finish)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
        }
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6).delay(0.1)) { stamp = true }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        .onChange(of: phase) { _, p in
            if p == .active { withAnimation { sound = SetupStatus.fullAccessConfirmed } }
        }
    }
}
