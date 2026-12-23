import ClubPokerCore
import Sentry
import SwiftUI

@main
struct ClubPokerApp: App {
    @UIApplicationDelegateAdaptor(PushNotificationCoordinator.self) private var pushCoordinator
    @StateObject private var coordinator = AppCoordinator()
    @State private var showSplash = true

    init() {
        SentrySDK.start { options in
            options.dsn = "https://705eb36ced60f264e6fe833f33193eac@o4512620892979200.ingest.us.sentry.io/4512621804781568"
            #if DEBUG || CLUBPOKER_SANDBOX_BUILD
            options.environment = "sandbox"
            #else
            options.environment = "production"
            #endif
            let shortVer = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            let buildVer = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
            options.releaseName = "club-poker-ios@\(shortVer)+\(buildVer)"
            options.sendDefaultPii = false
            options.beforeSend = { event in
                SentryScrubber.scrubEvent(event)
            }
            options.beforeBreadcrumb = { breadcrumb in
                SentryScrubber.scrubBreadcrumb(breadcrumb)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                MainNavigationView(coordinator: coordinator)

                if showSplash {
                    AnimatedSplashOverlay {
                        showSplash = false
                    }
                    .zIndex(100)
                }
            }
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                coordinator.handleIncomingURL(url)
            }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if let url = activity.webpageURL {
                    coordinator.handleIncomingURL(url)
                }
            }
        }
    }
}

/// Seamless animated handoff from iOS's static `UILaunchScreen` (`LaunchBg` + centered `LaunchLogo`).
/// Runs non-blockingly over `MainNavigationView` while session restore happens underneath.
private struct AnimatedSplashOverlay: View {
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glowOpacity: Double = 0
    @State private var glowScale: CGFloat = 0.82
    @State private var logoScale: CGFloat = 1.0
    @State private var logoBorderOpacity: Double = 0
    @State private var ring1Scale: CGFloat = 0.92
    @State private var ring1Opacity: Double = 0
    @State private var ring2Scale: CGFloat = 0.92
    @State private var ring2Opacity: Double = 0
    @State private var textOpacity: Double = 0
    @State private var textOffsetY: CGFloat = 14
    @State private var dismissOpacity: Double = 1
    @State private var dismissScale: CGFloat = 1.0

    var body: some View {
        ZStack {
            // Exact base color from LaunchBg.colorset for zero-flash handoff from UILaunchScreen
            Color("LaunchBg")
                .ignoresSafeArea()

            // Radial felt + gold ambient bloom
            RadialGradient(
                colors: [
                    PokerColors.gold.opacity(0.18),
                    PokerColors.feltCenter.opacity(0.45),
                    Color.clear
                ],
                center: .center,
                startRadius: 16,
                endRadius: 260
            )
            .scaleEffect(glowScale)
            .opacity(glowOpacity)
            .ignoresSafeArea()

            // Expanding gold chip-ring ripples centered on the logo
            Circle()
                .strokeBorder(PokerColors.gold.opacity(0.55), lineWidth: 2)
                .frame(width: 132, height: 132)
                .scaleEffect(ring1Scale)
                .opacity(ring1Opacity)

            Circle()
                .strokeBorder(PokerColors.gold.opacity(0.32), lineWidth: 1.5)
                .frame(width: 132, height: 132)
                .scaleEffect(ring2Scale)
                .opacity(ring2Opacity)

            // Exact 120×120 centered LaunchLogo matching UILaunchScreen
            Image("LaunchLogo")
                .resizable()
                .scaledToFill()
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    PokerColors.gold.opacity(0.9),
                                    PokerColors.gold.opacity(0.25)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.75
                        )
                        .opacity(logoBorderOpacity)
                )
                .shadow(color: PokerColors.gold.opacity(0.22 * glowOpacity), radius: 22, x: 0, y: 6)
                .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 8)
                .scaleEffect(logoScale)

            // Title & suit pips positioned cleanly below the centered logo without shifting the logo
            VStack(spacing: 6) {
                Text("Ace Kicker")
                    .font(.system(size: 30, weight: .heavy))
                    .tracking(0.4)
                    .foregroundColor(PokerColors.textPrimary)

                Text("Private Home Games")
                    .font(.system(size: 13, weight: .medium))
                    .tracking(0.6)
                    .foregroundColor(PokerColors.textMuted)

                Text("♠   ♥   ♦   ♣")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(PokerColors.gold.opacity(0.85))
                    .padding(.top, 4)
            }
            .offset(y: 118 + textOffsetY)
            .opacity(textOpacity)
        }
        .scaleEffect(dismissScale)
        .opacity(dismissOpacity)
        .allowsHitTesting(dismissOpacity > 0.1)
        .task {
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.25)) {
                    glowOpacity = 1
                    logoBorderOpacity = 1
                    textOpacity = 1
                    textOffsetY = 0
                }
                try? await Task.sleep(nanoseconds: 550_000_000)
                withAnimation(.easeInOut(duration: 0.25)) {
                    dismissOpacity = 0
                }
                try? await Task.sleep(nanoseconds: 260_000_000)
                onFinished()
                return
            }

            // Phase 1: Ambient glow + logo spring pulse + expanding gold chip rings
            withAnimation(.easeOut(duration: 0.55)) {
                glowOpacity = 1
                glowScale = 1.15
                logoBorderOpacity = 1
            }

            withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) {
                logoScale = 1.07
            }

            ring1Opacity = 0.85
            withAnimation(.easeOut(duration: 0.75)) {
                ring1Scale = 1.85
                ring1Opacity = 0
            }

            // Phase 2: Second gold ripple + title reveal + logo settles
            try? await Task.sleep(nanoseconds: 150_000_000)
            ring2Opacity = 0.65
            withAnimation(.easeOut(duration: 0.82)) {
                ring2Scale = 2.25
                ring2Opacity = 0
            }

            withAnimation(.spring(response: 0.48, dampingFraction: 0.78)) {
                logoScale = 1.0
                textOpacity = 1
                textOffsetY = 0
            }

            // Phase 3: Hold briefly so brand reads cleanly, then dissolve into the live app
            try? await Task.sleep(nanoseconds: 780_000_000)
            withAnimation(.easeInOut(duration: 0.30)) {
                dismissOpacity = 0
                dismissScale = 1.04
            }

            try? await Task.sleep(nanoseconds: 310_000_000)
            onFinished()
        }
    }
}

private struct DismissKeyboardTapInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> InstallerView {
        InstallerView()
    }

    func updateUIView(_ uiView: InstallerView, context: Context) {}

    final class InstallerView: UIView, UIGestureRecognizerDelegate {
        private weak var installedTarget: UIView?
        private var tapRecognizer: UITapGestureRecognizer?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            removeRecognizer()
            guard let host = findContainerView() else { return }
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleBackgroundTap))
            tap.cancelsTouchesInView = false
            tap.delegate = self
            host.addGestureRecognizer(tap)
            installedTarget = host
            tapRecognizer = tap
        }

        private func findContainerView() -> UIView? {
            var current: UIView? = self
            while let parent = current?.superview {
                if parent is UIScrollView {
                    return parent
                }
                current = parent
            }
            return window?.rootViewController?.view ?? superview
        }

        private func removeRecognizer() {
            if let installedTarget, let tapRecognizer {
                installedTarget.removeGestureRecognizer(tapRecognizer)
            }
            installedTarget = nil
            tapRecognizer = nil
        }

        deinit {
            removeRecognizer()
        }

        @objc private func handleBackgroundTap() {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var current: UIView? = touch.view
            while let view = current {
                if view is UITextField || view is UITextView || view is UIControl {
                    return false
                }
                current = view.superview
            }
            return true
        }
    }
}

extension View {
    func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    func dismissKeyboardOnTap() -> some View {
        background(DismissKeyboardTapInstaller())
    }

    func keyboardDoneToolbar() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    dismissKeyboard()
                }
                .fontWeight(.semibold)
                .foregroundStyle(PokerColors.gold)
            }
        }
    }
}

/// Shared compact gold pill dismiss button used consistently across all iOS modal sheets.
struct SheetDonePillButton: View {
    let title: String
    let disabled: Bool
    let action: () -> Void

    init(_ title: String = "Done", disabled: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.disabled = disabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(PokerColors.gold.opacity(disabled ? 0.5 : 1.0))
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .background(PokerColors.surfaceElevated.opacity(0.85), in: Capsule())
                .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

/// Shared dark modal sheet header bar with left-aligned title, optional trailing actions,
/// and the consistent right-aligned gold `Done` pill button.
struct SheetHeaderBar<TrailingExtra: View>: View {
    let title: String
    let doneTitle: String
    let doneDisabled: Bool
    let onDismiss: () -> Void
    let trailingExtra: TrailingExtra

    init(
        title: String,
        doneTitle: String = "Done",
        doneDisabled: Bool = false,
        onDismiss: @escaping () -> Void,
        @ViewBuilder trailingExtra: () -> TrailingExtra
    ) {
        self.title = title
        self.doneTitle = doneTitle
        self.doneDisabled = doneDisabled
        self.onDismiss = onDismiss
        self.trailingExtra = trailingExtra()
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(PokerColors.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            trailingExtra
            SheetDonePillButton(doneTitle, disabled: doneDisabled, action: onDismiss)
        }
    }
}

extension SheetHeaderBar where TrailingExtra == EmptyView {
    init(
        title: String,
        doneTitle: String = "Done",
        doneDisabled: Bool = false,
        onDismiss: @escaping () -> Void
    ) {
        self.init(
            title: title,
            doneTitle: doneTitle,
            doneDisabled: doneDisabled,
            onDismiss: onDismiss,
            trailingExtra: { EmptyView() }
        )
    }
}
