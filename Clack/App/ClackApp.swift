import SwiftUI
import ClackKit
import UIKit

@main
struct ClackApp: App {
    @AppStorage("setupDone") private var setupDone = false

    init() {
        #if DEBUG
        // -clackDebugPro YES / -clackDebugTheme mechanical: test themes without a purchase
        let args = UserDefaults.standard
        if args.object(forKey: "clackDebugPro") != nil { ClackStore.shared.proUnlocked = args.bool(forKey: "clackDebugPro") }
        if let t = args.string(forKey: "clackDebugTheme").flatMap(ThemeID.init(rawValue:)) { ClackStore.shared.chosenTheme = t }
        NSLog("CLACKDEBUG strikes typewriter lifetime=%d mechanical lifetime=%d",
              ClackStore.shared.lifetimeStrikes(.typewriter), ClackStore.shared.lifetimeStrikes(.mechanical))
        #endif
    }
    var body: some Scene {
        WindowGroup {
            if setupDone {
                HomeScreen()
            } else {
                OnboardingFlow { withAnimation { setupDone = true } }
            }
        }
    }
}

/// After setup: the typing page, with a quiet status line.
struct HomeScreen: View {
    @Environment(\.scenePhase) private var phase
    @State private var added = SetupStatus.keyboardAdded
    @State private var sound = SetupStatus.fullAccessConfirmed

    var body: some View {
        TryItScreen(headline: status, cta: added && sound ? nil : "Finish setup") {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        }
        .onChange(of: phase) { _, p in
            guard p == .active else { return }
            added = SetupStatus.keyboardAdded
            sound = SetupStatus.fullAccessConfirmed
        }
    }

    private var status: String {
        if !added { return "Clack isn't turned on in Settings yet." }
        if !sound { return "Sound is off: turn on Allow Full Access." }
        return "Clack is on in every app."
    }
}

/// A sheet of paper you type on with Clack.
struct TryItScreen: View {
    let headline: String
    let cta: String?
    var action: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var keyboardAdded = SetupStatus.keyboardAdded
    @State private var clackActive = false
    @State private var editing = false

    var body: some View {
        ZStack(alignment: .top) {
            // anywhere outside the paper card puts the keyboard away
            Ink.paper.ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { dismissKeyboard() }
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Clack").font(Ink.title(30)).foregroundStyle(Ink.ink)
                    Spacer()
                    if editing {
                        Button { dismissKeyboard() } label: {
                            Image(systemName: "keyboard.chevron.compact.down")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Ink.ink)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(Color.black.opacity(0.06)))
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("Hide keyboard")
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .allowsHitTesting(true)
                Text(headline).font(Ink.body(16)).foregroundStyle(Ink.faded)
                    .allowsHitTesting(false)
                if !keyboardAdded {
                    Text("Clack isn't turned on yet, so this is Apple's keyboard. Set it up once and Clack works in every app.")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Ink.red)
                        .allowsHitTesting(false)
                } else if !clackActive {
                    (Text("Tap ") + Text(Image(systemName: "globe")) + Text(" under the keyboard to switch to Clack."))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Ink.red)
                        .allowsHitTesting(false)
                }
                if let cta {
                    InkButton(title: cta, action: action).padding(.top, 6)
                }
                PaperTextView(realClackActive: $clackActive, editing: $editing)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(height: 150)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.white.opacity(0.7))
                            .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
                    )
                    .padding(.top, 4)
                Spacer(minLength: 0).allowsHitTesting(false)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: editing)
        .onChange(of: phase) { _, p in
            if p == .active { keyboardAdded = SetupStatus.keyboardAdded }
        }
    }
}

func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// The typing sheet: a plain text view, so iOS shows whichever keyboard the user
/// has active (Clack once it's turned on) exactly as in any other app. The app never
/// draws its own copy of the keyboard.
struct PaperTextView: UIViewRepresentable {
    @Binding var realClackActive: Bool
    @Binding var editing: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.backgroundColor = .clear
        tv.font = UIFont(name: "AmericanTypewriter", size: 20)
        tv.textColor = UIColor(white: 0.12, alpha: 1)
        tv.autocorrectionType = .no
        tv.alwaysBounceVertical = true
        tv.textContainerInset = UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
        tv.keyboardDismissMode = .onDrag   // any drag on the paper puts the keyboard away
        tv.delegate = context.coordinator
        context.coordinator.textView = tv
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.modeChanged),
                                               name: UITextInputMode.currentInputModeDidChangeNotification, object: nil)
        DispatchQueue.main.async {
            tv.becomeFirstResponder()
            context.coordinator.modeChanged()
        }
        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: PaperTextView
        weak var textView: UITextView?
        init(_ p: PaperTextView) { parent = p }

        @objc func modeChanged() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let tv = self.textView else { return }
                let active = SetupStatus.isClack(tv.textInputMode)
                if self.parent.realClackActive != active { self.parent.realClackActive = active }
            }
        }

        func textViewDidBeginEditing(_ textView: UITextView) { if !parent.editing { parent.editing = true }; modeChanged() }
        func textViewDidEndEditing(_ textView: UITextView) { if parent.editing { parent.editing = false } }
    }
}
