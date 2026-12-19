import CarrierCore
import CarrierUI
import SwiftUI
import UIKit

/// The cover's own window, above everything of the app (sheets, alerts, the keyboard's own window aside), hidden until the lock needs it.
/// A window is what covers a presented sheet too, and a modal one keeps VoiceOver from reading what is under it.
@MainActor final class LockWindow {
    private var window: UIWindow?
    private var previousKey: UIWindow?

    func install(in scene: UIWindowScene, lock: AppLock) {
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        // the theme's window color can be translucent: this one never is
        window.backgroundColor = .systemBackground
        let host = UIHostingController(rootView: LockCover(lock: lock).themed())
        host.view.backgroundColor = .clear
        host.view.accessibilityViewIsModal = true
        window.rootViewController = host
        window.isHidden = true
        self.window = window
        show(lock.showsCover, locked: lock.locked)
    }

    func show(_ visible: Bool, locked: Bool) {
        guard let window else { return }
        if visible {
            window.layer.removeAllAnimations()
            window.alpha = 1
            if locked, window.isKeyWindow == false {
                previousKey = window.windowScene?.keyWindow
                // the keyboard of what was being typed goes with the old key window
                previousKey?.endEditing(true)
                window.makeKeyAndVisible()
            } else {
                window.isHidden = false
            }
        } else if window.isHidden == false {
            let restore = previousKey
            previousKey = nil
            UIView.animate(withDuration: 0.18) { window.alpha = 0 } completion: { finished in
                guard finished else { return }
                window.isHidden = true
                restore?.makeKey()
            }
        }
    }
}

/// Finds the app's scene as soon as the root is in a window, and hands it to the lock.
struct LockInstaller: UIViewRepresentable {
    let lock: AppLock

    func makeUIView(context: Context) -> UIView { Finder(lock: lock) }
    func updateUIView(_ uiView: UIView, context: Context) {}

    private final class Finder: UIView {
        let lock: AppLock
        init(lock: AppLock) {
            self.lock = lock
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }
        @available(*, unavailable) required init?(coder: NSCoder) { nil }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let scene = window?.windowScene else { return }
            MainActor.assumeIsolated { lock.install(in: scene) }
        }
    }
}

/// What the cover draws: only the mark while the app is away, and with the lock the title, a line and the one button. Opaque on purpose: what the app switcher keeps is a picture of this, and nothing of the app may show through.
struct LockCover: View {
    let lock: AppLock

    /// Centered while it fits; at the largest text sizes or in landscape it scrolls from its top, so Unlock is always one swipe away.
    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground).ignoresSafeArea())
        .themedWindowBackground()
    }

    private var content: some View {
        VStack(spacing: Tokens.Space.s16) {
            OnboardingIcon(side: 64)
            if lock.locked {
                OnboardingHeading(title: Copy.phoneLockTitle(), lead: Copy.phoneLockLine())
                Button { lock.unlock() } label: {
                    Label(Copy.phoneLockUnlock(), icon: .lockOpen, size: 18).padding(.horizontal, Tokens.Space.s8)
                }
                .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large)
                .disabled(lock.evaluating)
                .padding(.top, Tokens.Space.s8)
            }
        }
        .padding(.horizontal, Tokens.Space.s24).padding(.vertical, Tokens.Space.s16)
        .frame(maxWidth: .infinity)
    }
}
