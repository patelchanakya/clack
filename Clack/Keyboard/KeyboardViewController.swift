import UIKit
import ClackKit

final class KeyboardViewController: UIInputViewController {
    private var engine: KeyboardEngine!
    private var heightConstraint: NSLayoutConstraint?
    private var counter: StrikeCounter?

    override func viewDidLoad() {
        super.viewDidLoad()
        let proxy = { [unowned self] in self.textDocumentProxy }
        engine = KeyboardEngine(target: TextTarget(
            insert: { proxy().insertText($0) },
            deleteBackward: { proxy().deleteBackward() },
            contextBefore: { proxy().documentContextBeforeInput },
            autocapitalization: { proxy().autocapitalizationType ?? .sentences },
            returnKeyType: { proxy().returnKeyType ?? .default }
        ))
        engine.onGlobe = { [unowned self] in self.advanceToNextInputMode() }
        engine.onStrike = { [unowned self] in self.counter?.strike() }

        let kb = engine.view
        kb.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(kb)
        NSLayoutConstraint.activate([
            kb.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            kb.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            kb.topAnchor.constraint(equalTo: view.topAnchor),
            kb.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        let h = view.heightAnchor.constraint(equalToConstant: KeyboardView.height(forWidth: UIScreen.main.bounds.width))
        h.priority = UILayoutPriority(999)
        h.isActive = true
        heightConstraint = h
        // light/dark flips while the keyboard is up: re-read what the app asks for
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (vc: KeyboardViewController, _: UITraitCollection) in
            vc.syncAppearance()
        }
    }

    private func syncAppearance() {
        engine?.view.requestedAppearance = textDocumentProxy.keyboardAppearance ?? .default
        engine?.view.refreshAppearance()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        SetupStatus.recordKeyboardLaunch(hasFullAccess: hasFullAccess)
        // the App Group (chosen theme, Pro, strike counts) is only reachable with Full Access
        engine.setTheme(ClackStore.shared.effectiveTheme(fullAccess: hasFullAccess))
        counter = hasFullAccess ? StrikeCounter(store: .shared, theme: engine.theme) : nil
        engine.useCustomSound = hasFullAccess
        engine.useHaptics = hasFullAccess
        engine.showGlobe = needsInputModeSwitchKey
        syncAppearance()
        engine.start()
        engine.textDidChange()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        engine.view.disableSystemGestureDelays()
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        counter?.flush()
        engine.stop()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let w = view.bounds.width > 0 ? view.bounds.width : UIScreen.main.bounds.width
        heightConstraint?.constant = KeyboardView.height(forWidth: w)
    }

    override func textDidChange(_ textInput: UITextInput?) {
        engine?.textDidChange()
        syncAppearance()
    }
}
