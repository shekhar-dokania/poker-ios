import AuthenticationServices
import ClubPokerCore
import SwiftUI

struct AuthScreen: View {
    let api: PokerApiClient
    let initialServerUrl: String
    let onServerUrlChanged: (String) -> Void
    let onAuthenticated: (UserSession) -> Void
    var remoteConfig: RemoteConfig = .default
    var pendingLinkContext: String? = nil

    @State private var serverUrl: String
    @State private var serverUrlError: String?
    @State private var displayName: String = "Shekhar"
    @State private var displayNameError: String?
    @State private var gateState = AuthGateState()
    @State private var showServerPicker = false
    @State private var showFairDealGuide = false
    @State private var logoTapCount = 0
    @State private var lastLogoTapAt: Date = .distantPast
    @State private var providers = AuthProvidersResponse()
    @State private var providersLoaded = false
    @State private var providerFetchFailed = false
    @State private var providerFetchTask: Task<Void, Never>?
    @State private var socialService: SocialAuthService
    @State private var phoneState = PhoneAuthState()
    @State private var phoneAuthTask: Task<Void, Never>?
    @State private var lastDiscoveryServerUrl: String

    init(
        api: PokerApiClient,
        initialServerUrl: String,
        onServerUrlChanged: @escaping (String) -> Void = { _ in },
        onAuthenticated: @escaping (UserSession) -> Void,
        remoteConfig: RemoteConfig = .default,
        pendingLinkContext: String? = nil
    ) {
        self.api = api
        let resolvedInitialUrl = ServerEnvironment.resolveAllowedServerUrl(initialServerUrl)
        self.initialServerUrl = resolvedInitialUrl
        self.onServerUrlChanged = onServerUrlChanged
        self.onAuthenticated = onAuthenticated
        self.remoteConfig = remoteConfig
        self.pendingLinkContext = pendingLinkContext
        _serverUrl = State(initialValue: resolvedInitialUrl)
        _socialService = State(initialValue: SocialAuthService(api: api))
        _lastDiscoveryServerUrl = State(initialValue: resolvedInitialUrl)
    }

    private var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    private var activePreset: ServerPreset {
        ServerEnvironment.presetFor(serverUrl)
    }

    private var activeLabel: String {
        ServerEnvironment.shortLabel(serverUrl)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [PokerColors.feltEdge, PokerColors.deepBg, Color(hex: 0x040A08)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // Subtle atmospheric emerald-gold radial spotlight behind the brand emblem
            RadialGradient(
                colors: [
                    PokerColors.goldBright.opacity(0.11),
                    PokerColors.feltCenter.opacity(0.32),
                    PokerColors.feltEdge.opacity(0.10),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 0.24),
                startRadius: 16,
                endRadius: 310
            )
            .ignoresSafeArea()

            if let errMsg = gateState.errorMessage {
                VStack {
                    TopMessageBannerView(
                        message: errMsg,
                        tone: .error,
                        opaqueBackground: true,
                        onDismiss: { gateState.errorMessage = nil }
                    )
                    .frame(maxWidth: 460)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    Spacer()
                }
                .zIndex(20)
            }

            GeometryReader { geo in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Spacer(minLength: 24)

                        VStack(spacing: 22) {
                            // Brand emblem using the actual app icon artwork
                            VStack(spacing: 14) {
                                ZStack {
                                    Circle()
                                        .fill(
                                            RadialGradient(
                                                colors: [
                                                    PokerColors.goldBright.opacity(0.28),
                                                    PokerColors.feltCenter.opacity(0.22),
                                                    PokerColors.gold.opacity(0.06),
                                                    Color.clear
                                                ],
                                                center: .center,
                                                startRadius: 16,
                                                endRadius: 86
                                            )
                                        )
                                        .frame(width: 172, height: 172)

                                    Image("LaunchLogo")
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 104, height: 104)
                                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                                .strokeBorder(
                                                    LinearGradient(
                                                        colors: [
                                                            PokerColors.goldBright.opacity(0.9),
                                                            PokerColors.borderGold
                                                        ],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    ),
                                                    lineWidth: 1.5
                                                )
                                        )
                                        .shadow(color: Color.black.opacity(0.45), radius: 16, x: 0, y: 10)
                                        .onTapGesture {
                                            guard ServerEnvironment.allowsSandboxProdSwitch else { return }
                                            let now = Date()
                                            if now.timeIntervalSince(lastLogoTapAt) > 2.0 {
                                                logoTapCount = 1
                                            } else {
                                                logoTapCount += 1
                                            }
                                            lastLogoTapAt = now
                                            if logoTapCount >= 5 {
                                                logoTapCount = 0
                                                showServerPicker = true
                                            }
                                        }
                                }
                                .frame(height: 116)

                                VStack(spacing: 6) {
                                    Text("Ace Kicker")
                                        .font(.system(size: 34, weight: .heavy))
                                        .tracking(0.3)
                                        .foregroundColor(PokerColors.textPrimary)
                                    Text("Private home games • Low-latency NLH, PLO4 & PLO5")
                                        .font(PokerTypography.bodyMedium)
                                        .foregroundColor(PokerColors.textMuted)
                                        .multilineTextAlignment(.center)
                                    FairDealTrustPill {
                                        showFairDealGuide = true
                                    }
                                    .padding(.top, 4)
                                    if !isDebugBuild && ServerEnvironment.allowsSandboxProdSwitch && activePreset == .fly {
                                        ProdWarningPill {
                                            showServerPicker = true
                                        }
                                        .padding(.top, 4)
                                    }
                                }
                            }

                            if let pendingLinkContext,
                               !pendingLinkContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            {
                                HStack(spacing: 10) {
                                    Image(systemName: "link.circle.fill")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundColor(PokerColors.gold)
                                    Text(pendingLinkContext)
                                        .font(PokerTypography.bodyMedium.weight(.semibold))
                                        .foregroundColor(PokerColors.textPrimary)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(PokerColors.gold.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(PokerColors.borderGold, lineWidth: 1)
                                )
                                .accessibilityIdentifier("auth_pending_link_banner")
                            }

                    #if DEBUG
                    // Server Environment card (Debug-only; TestFlight/Release always uses Fly.io)
                    PokerSurfaceCard(accentBorder: false, cornerRadius: 16, padding: 14) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                HStack(spacing: 6) {
                                    Image(systemName: "server.rack")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(PokerColors.gold)
                                    Text("Server Environment")
                                        .font(PokerTypography.bodyMedium.weight(.semibold))
                                        .foregroundColor(PokerColors.textPrimary)
                                }
                                Spacer()
                                Button {
                                    showServerPicker = true
                                } label: {
                                    HStack(spacing: 4) {
                                        Text("Active: \(activeLabel)")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundColor(PokerColors.goldBright)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundColor(PokerColors.gold)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(PokerColors.gold.opacity(0.14), in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(PokerColors.borderGold, lineWidth: 1)
                                    )
                                }
                                .disabled(gateState.loading)
                            }

                            HStack(spacing: 8) {
                                ForEach(ServerPreset.allCases, id: \.self) { preset in
                                    let selected = activePreset == preset
                                    Button {
                                        if let url = preset.url {
                                            selectPreset(url)
                                        } else {
                                            showServerPicker = true
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            if selected {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundColor(PokerColors.goldBright)
                                            }
                                            Text(preset.label)
                                                .font(.system(size: 12, weight: selected ? .bold : .medium))
                                                .foregroundColor(selected ? PokerColors.goldBright : PokerColors.textPrimary)
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .frame(minHeight: 38)
                                        .padding(.horizontal, 6)
                                        .background(selected ? PokerColors.gold.opacity(0.14) : PokerColors.deepBg.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(
                                                    selected ? PokerColors.borderGold : PokerColors.borderSubtle,
                                                    lineWidth: selected ? 1.25 : 1
                                                )
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(gateState.loading)
                                }
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Server URL")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(PokerColors.textMuted)
                                TextField("http://127.0.0.1:8443", text: $serverUrl)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .keyboardType(.URL)
                                    .font(.system(size: 14, design: .monospaced))
                                    .foregroundColor(PokerColors.textPrimary)
                                    .pokerTextFieldChrome(isError: serverUrlError != nil)
                                    .onChange(of: serverUrl) { oldVal, newVal in
                                        if serverUrlError != nil {
                                            if case let .failure(err) = api.normalizeAndValidateServerUrl(newVal) {
                                                serverUrlError = err.userFriendlyMessage(fallback: "Invalid server URL")
                                            } else {
                                                serverUrlError = nil
                                            }
                                        }
                                        if oldVal.trimmingCharacters(in: .whitespacesAndNewlines) != newVal.trimmingCharacters(in: .whitespacesAndNewlines) {
                                            resetPhoneAuthForServerChange()
                                        }
                                        scheduleProviderDiscovery(debounceMs: 350)
                                    }
                                if let serverUrlError {
                                    Text(serverUrlError)
                                        .font(.system(size: 11))
                                        .foregroundColor(PokerColors.errorTint)
                                }
                            }
                        }
                    }
                    #endif

                    // Sign-In Card (Phone OTP + Social Providers when advertised & enabled)
                    let showPhone = providers.phone.enabled && remoteConfig.auth.phoneEnabled
                    let showFacebook = (isDebugBuild || remoteConfig.auth.facebookEnabled) && providers.facebook.enabled
                    let showApple = providers.apple.enabled && remoteConfig.auth.appleEnabled
                    let showGoogle = providers.google.enabled && remoteConfig.auth.googleEnabled
                    let isAnyAuthLoading = gateState.loading || phoneState.loading
                    if showPhone || showApple || showGoogle || showFacebook {
                        PokerSurfaceCard(accentBorder: false, cornerRadius: 16, padding: 16) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Sign In")
                                    .font(.system(size: 12, weight: .bold))
                                    .tracking(0.6)
                                    .textCase(.uppercase)
                                    .foregroundColor(PokerColors.textMuted)
                                    .padding(.bottom, 2)

                                if showPhone {
                                    phoneAuthSection(isAnyAuthLoading: isAnyAuthLoading)

                                    if showApple || showGoogle || showFacebook {
                                        HStack(spacing: 10) {
                                            PokerHairlineDivider()
                                            Text("OR")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundColor(PokerColors.textMuted)
                                            PokerHairlineDivider()
                                        }
                                        .padding(.vertical, 4)
                                    }
                                }

                                if showApple {
                                    Button {
                                        submitSocialSignIn { normalizedUrl in
                                            try await socialService.signInWithApple(baseUrl: normalizedUrl, config: providers.apple)
                                        }
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: "apple.logo")
                                                .font(.system(size: 18, weight: .semibold))
                                            Text("Continue with Apple")
                                                .font(.system(size: 15, weight: .semibold))
                                        }
                                        .foregroundColor(.black)
                                        .frame(maxWidth: .infinity)
                                        .frame(minHeight: 50)
                                        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .accessibilityIdentifier("auth_apple_btn")
                                    .disabled(isAnyAuthLoading)
                                }

                                if showGoogle {
                                    Button {
                                        submitSocialSignIn { normalizedUrl in
                                            try await socialService.signInWithGoogle(baseUrl: normalizedUrl, config: providers.google)
                                        }
                                    } label: {
                                        HStack(spacing: 10) {
                                            Text("G")
                                                .font(.system(size: 16, weight: .black))
                                                .foregroundColor(Color(hex: 0x4285F4))
                                                .frame(width: 24, height: 24)
                                                .background(Color(hex: 0xF1F5F9))
                                                .clipShape(Circle())
                                            Text("Continue with Google")
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundColor(PokerColors.textPrimary)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .frame(minHeight: 50)
                                        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
                                        )
                                    }
                                    .accessibilityIdentifier("auth_google_btn")
                                    .disabled(isAnyAuthLoading)
                                }

                                if showFacebook {
                                    Button {
                                        submitSocialSignIn { normalizedUrl in
                                            try await socialService.signInWithFacebook(baseUrl: normalizedUrl, config: providers.facebook)
                                        }
                                    } label: {
                                        HStack(spacing: 10) {
                                            Text("f")
                                                .font(.system(size: 18, weight: .black))
                                                .foregroundColor(.white)
                                                .frame(width: 24, height: 24)
                                            Text("Continue with Facebook")
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundColor(.white)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .frame(minHeight: 50)
                                        .background(Color(hex: 0x1877F2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .accessibilityIdentifier("auth_facebook_btn")
                                    .disabled(isAnyAuthLoading)
                                }
                            }
                        }
                    }

                    // Dev Sign-In Card (Debug-only; hidden in TestFlight/Release)
                    if isDebugBuild && (!providersLoaded || providers.devLoginEnabled) {
                        PokerSurfaceCard(accentBorder: true, cornerRadius: 16, padding: 16) {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text("Dev / Sandbox Sign-In")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(PokerColors.goldBright)
                                    Spacer()
                                    PokerStatusPill(text: activeLabel, tone: .neutral)
                                }

                                Text("Sign in with any nickname (1–32 chars) on \(activeLabel).")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(PokerColors.textMuted)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Player Nickname")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(PokerColors.textMuted)
                                    TextField("Enter nickname", text: $displayName)
                                        .accessibilityIdentifier("auth_dev_name_input")
                                        .textInputAutocapitalization(.words)
                                        .autocorrectionDisabled()
                                        .font(.system(size: 15))
                                        .foregroundColor(PokerColors.textPrimary)
                                        .pokerTextFieldChrome(isError: displayNameError != nil)
                                        .onChange(of: displayName) { _, _ in
                                            if displayNameError != nil {
                                                _ = validateDisplayName()
                                            }
                                        }
                                    if let displayNameError {
                                        Text(displayNameError)
                                            .font(.system(size: 11))
                                            .foregroundColor(PokerColors.errorTint)
                                    }
                                }

                                let trimmedPreview = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                                PokerPrimaryButton(
                                    "Enter Club as \(trimmedPreview.isEmpty ? "Player" : trimmedPreview)",
                                    systemImage: "person.badge.key.fill",
                                    isLoading: gateState.loading,
                                    action: submitDevSignIn
                                )
                                .accessibilityIdentifier("auth_dev_signin_btn")
                            }
                        }
                    } else if !providersLoaded && providerFetchFailed {
                        PokerSurfaceCard(accentBorder: false, cornerRadius: 14, padding: 16) {
                            VStack(spacing: 10) {
                                Text("Unable to reach server")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundColor(PokerColors.textPrimary)
                                Text("Check your connection and try again.")
                                    .font(.system(size: 12))
                                    .foregroundColor(PokerColors.textMuted)
                                PokerPrimaryButton("Retry") {
                                    scheduleProviderDiscovery(debounceMs: 0)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else if !providersLoaded {
                        PokerSurfaceCard(accentBorder: false, cornerRadius: 14, padding: 14) {
                            HStack(spacing: 10) {
                                ProgressView()
                                    .tint(PokerColors.gold)
                                Text("Loading sign-in options…")
                                    .font(.system(size: 13))
                                    .foregroundColor(PokerColors.textMuted)
                            }
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                    } else if !showPhone && !showApple && !showGoogle && !showFacebook {
                        PokerSurfaceCard(accentBorder: false, cornerRadius: 14, padding: 14) {
                            Text("No sign-in methods are enabled on this server.")
                                .font(.system(size: 13))
                                .foregroundColor(PokerColors.textMuted)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }

                            VStack(spacing: 6) {
                                Text("Play-money home games • 18+")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(PokerColors.textMuted.opacity(0.7))
                                Text("By continuing, you agree to our Terms of Service & Privacy Policy")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(PokerColors.textMuted.opacity(0.7))
                                    .multilineTextAlignment(.center)
                                HStack(spacing: 8) {
                                    if let termsUrl = URL(string: remoteConfig.urls.termsUrl) {
                                        Link("Terms of Service", destination: termsUrl)
                                    }
                                    Text("•")
                                    if let privacyUrl = URL(string: remoteConfig.urls.privacyUrl) {
                                        Link("Privacy Policy", destination: privacyUrl)
                                    }
                                }
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(PokerColors.gold.opacity(0.8))
                            }
                            .padding(.top, 2)
                        }
                        .frame(maxWidth: 420)
                        .padding(.horizontal, 24)

                        Spacer(minLength: 24)
                    }
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .onAppear {
            scheduleProviderDiscovery(debounceMs: 0)
        }
        .onDisappear {
            providerFetchTask?.cancel()
            phoneAuthTask?.cancel()
            phoneAuthTask = nil
        }
        .sheet(isPresented: $showFairDealGuide) {
            FairDealSecuritySheetView(
                liveContext: nil,
                onDismiss: { showFairDealGuide = false }
            )
        }
        #if DEBUG || CLUBPOKER_SANDBOX_BUILD
        .sheet(isPresented: $showServerPicker) {
            ServerEnvironmentPickerView(
                title: isDebugBuild ? "Select Server" : "Switch Environment",
                subtitle: isDebugBuild
                    ? "Choose Localhost, Mac LAN Wi-Fi, or enter a custom server URL."
                    : "TestFlight defaults to Fly Sandbox. Switch to Production only to debug live issues.",
                confirmLabel: "Use Server",
                initialServerUrl: serverUrl,
                restrictedToSandboxAndProd: !isDebugBuild,
                onConfirm: { normalized in
                    selectPreset(normalized)
                    showServerPicker = false
                },
                onDismiss: { showServerPicker = false }
            )
        }
        #endif
        .sheet(
            isPresented: Binding(
                get: { gateState.pendingAgeSession != nil },
                set: { presented in
                    if !presented && !gateState.loading {
                        gateState = AuthFlowReducer.cancelAgeGate(gateState)
                    }
                }
            )
        ) {
            if let pendingSession = gateState.pendingAgeSession {
                AgeVerificationSheet(
                    gateState: gateState,
                    ageGateCopy: remoteConfig.auth.ageGateCopy,
                    termsUrlString: remoteConfig.urls.termsUrl,
                    privacyUrlString: remoteConfig.urls.privacyUrl,
                    onConfirm: {
                        Task {
                            gateState = AuthFlowReducer.startAgeConfirm(gateState)
                            let res = await api.confirmAge18Plus(
                                baseUrl: pendingSession.serverUrl,
                                authJwt: pendingSession.accessToken
                            )
                            switch res {
                            case .success:
                                if let rt = pendingSession.refreshToken?.trimmingCharacters(in: .whitespacesAndNewlines),
                                   !rt.isEmpty
                                {
                                    let refreshRes = await api.refreshSession(
                                        baseUrl: pendingSession.serverUrl,
                                        refreshToken: rt
                                    )
                                    switch refreshRes {
                                    case let .success(refreshedAuth):
                                        var upgraded = AuthFlowReducer.applyRefreshedAuth(pendingSession, auth: refreshedAuth)
                                        upgraded.ageVerified = true
                                        gateState = AuthGateState()
                                        onAuthenticated(upgraded)
                                    case let .failure(err):
                                        gateState = AuthFlowReducer.failAgeConfirm(gateState, message: err.localizedDescription)
                                    }
                                } else {
                                    let outcome = AuthFlowReducer.completeAgeConfirm(gateState)
                                    gateState = outcome.state
                                    if let verified = outcome.session {
                                        onAuthenticated(verified)
                                    }
                                }
                            case let .failure(err):
                                gateState = AuthFlowReducer.failAgeConfirm(gateState, message: err.localizedDescription)
                            }
                        }
                    },
                    onCancel: {
                        gateState = AuthFlowReducer.cancelAgeGate(gateState)
                    }
                )
            }
        }
    }

    private func resetPhoneAuthForServerChange() {
        phoneAuthTask?.cancel()
        phoneAuthTask = nil
        phoneState = PhoneAuthReducer.reset(providers: providers.phone)
    }

    private func selectPreset(_ targetUrl: String) {
        serverUrl = targetUrl
        serverUrlError = nil
        if lastDiscoveryServerUrl != targetUrl {
            resetPhoneAuthForServerChange()
        }
        onServerUrlChanged(targetUrl)
        scheduleProviderDiscovery(debounceMs: 0)
    }

    private func scheduleProviderDiscovery(debounceMs: UInt64) {
        providerFetchTask?.cancel()
        providerFetchFailed = false
        let rawUrl = serverUrl
        providerFetchTask = Task {
            if debounceMs > 0 {
                try? await Task.sleep(nanoseconds: debounceMs * 1_000_000)
                guard !Task.isCancelled else { return }
            }
            guard case let .success(normalized) = api.normalizeAndValidateServerUrl(rawUrl) else {
                providerFetchFailed = true
                return
            }
            let res = await api.getAuthProviders(baseUrl: normalized)
            guard !Task.isCancelled else { return }
            switch res {
            case let .success(fetched):
                let serverChanged = lastDiscoveryServerUrl != normalized
                lastDiscoveryServerUrl = normalized
                providers = fetched
                providersLoaded = true
                providerFetchFailed = false
                if serverChanged {
                    resetPhoneAuthForServerChange()
                } else {
                    phoneState = PhoneAuthReducer.syncProviders(phoneState, providers: fetched.phone)
                }
            case .failure:
                providerFetchFailed = true
            }
        }
    }

    @ViewBuilder
    private func phoneAuthSection(isAnyAuthLoading: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if phoneState.step == .enterPhone {
                Text("Continue with Phone")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)

                HStack(spacing: 8) {
                    Menu {
                        ForEach(phoneState.countryOptions) { option in
                            Button {
                                phoneState = PhoneAuthReducer.selectCountry(phoneState, country: option)
                            } label: {
                                Text("\(option.flagEmoji) \(option.name) (\(option.dialPrefix))")
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(phoneState.selectedCountry.flagEmoji)
                                .font(.system(size: 16))
                            Text(phoneState.selectedCountry.dialPrefix)
                                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                .foregroundColor(PokerColors.textPrimary)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(PokerColors.textMuted)
                        }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
                        )
                    }
                    .accessibilityIdentifier("auth_phone_country_btn")
                    .accessibilityLabel("Country calling code \(phoneState.selectedCountry.name) \(phoneState.selectedCountry.dialPrefix)")
                    .disabled(isAnyAuthLoading || phoneState.countryOptions.isEmpty)

                    TextField(
                        "Phone number",
                        text: Binding(
                            get: { phoneState.rawPhoneInput },
                            set: { phoneState = PhoneAuthReducer.updatePhoneInput(phoneState, input: $0) }
                        )
                    )
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                    .autocorrectionDisabled()
                    .font(.system(size: 15))
                    .foregroundColor(PokerColors.textPrimary)
                    .frame(minHeight: 24)
                    .pokerTextFieldChrome(isError: phoneState.errorMessage != nil)
                    .accessibilityIdentifier("auth_phone_input")
                    .disabled(isAnyAuthLoading)
                }

                if let err = phoneState.errorMessage {
                    Text(err)
                        .font(.system(size: 11.5))
                        .foregroundColor(PokerColors.errorTint)
                }

                PokerPrimaryButton(
                    "Send Code",
                    systemImage: "message.fill",
                    isLoading: phoneState.loading,
                    isDisabled: gateState.loading,
                    action: submitSendPhoneOtp
                )
                .accessibilityIdentifier("auth_phone_send_btn")
            } else {
                Text("Enter the \(phoneState.otpLength)-digit code sent to \(phoneState.phoneMasked ?? phoneState.normalizedPhone ?? "your phone").")
                    .font(.system(size: 12.5))
                    .foregroundColor(PokerColors.textMuted)

                TextField(
                    "6-digit code",
                    text: Binding(
                        get: { phoneState.otpCode },
                        set: { phoneState = PhoneAuthReducer.updateOtpCode(phoneState, input: $0) }
                    )
                )
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .autocorrectionDisabled()
                .font(.system(size: 18, weight: .bold, design: .monospaced))
                .foregroundColor(PokerColors.textPrimary)
                .pokerTextFieldChrome(isError: phoneState.errorMessage != nil)
                .accessibilityIdentifier("auth_phone_otp_input")
                .disabled(isAnyAuthLoading)

                if let err = phoneState.errorMessage {
                    Text(err)
                        .font(.system(size: 11.5))
                        .foregroundColor(PokerColors.errorTint)
                }

                PokerPrimaryButton(
                    "Verify & Continue",
                    systemImage: "checkmark.shield.fill",
                    isLoading: phoneState.loading,
                    isDisabled: gateState.loading,
                    action: submitVerifyPhoneOtp
                )
                .accessibilityIdentifier("auth_phone_verify_btn")

                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    let remaining = PhoneAuthReducer.remainingResendSeconds(phoneState, now: context.date)
                    HStack(spacing: 8) {
                        Button {
                            submitSendPhoneOtp()
                        } label: {
                            Text(remaining > 0 ? "Resend in \(remaining)s" : "Resend Code")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(remaining > 0 ? PokerColors.textMuted : PokerColors.gold)
                                .frame(minHeight: 44)
                                .padding(.horizontal, 6)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("auth_phone_resend_btn")
                        .disabled(remaining > 0 || isAnyAuthLoading)

                        Spacer()

                        Button {
                            phoneState = PhoneAuthReducer.changeNumber(phoneState)
                        } label: {
                            Text("Change Number")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                                .frame(minHeight: 44)
                                .padding(.horizontal, 6)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isAnyAuthLoading)
                    }
                }
            }
        }
    }

    private func submitSendPhoneOtp() {
        guard let normalizedUrl = validateServerUrl() else { return }
        let (nextState, e164) = PhoneAuthReducer.beginSendOtp(phoneState, now: Date())
        phoneState = nextState
        guard let e164 else { return }

        phoneAuthTask?.cancel()
        phoneAuthTask = Task {
            let res = await api.requestPhoneOtp(baseUrl: normalizedUrl, phone: e164)
            guard !Task.isCancelled else { return }
            phoneAuthTask = nil
            switch res {
            case let .success(dispatch):
                phoneState = PhoneAuthReducer.otpSent(phoneState, e164Phone: e164, response: dispatch, now: Date())
            case let .failure(err):
                if isBenignCancellationError(err) { return }
                phoneState = PhoneAuthReducer.applyOtpError(
                    phoneState,
                    error: err,
                    fallback: "Unable to send verification code. Please try again.",
                    now: Date()
                )
            }
        }
    }

    private func submitVerifyPhoneOtp() {
        guard let normalizedUrl = validateServerUrl() else { return }
        let (nextState, e164, code) = PhoneAuthReducer.beginVerifyOtp(phoneState)
        phoneState = nextState
        guard let e164, let code else { return }

        phoneAuthTask?.cancel()
        phoneAuthTask = Task {
            let res = await api.verifyPhoneOtp(baseUrl: normalizedUrl, phone: e164, code: code)
            guard !Task.isCancelled else { return }
            phoneAuthTask = nil
            switch res {
            case let .success(auth):
                phoneState.loading = false
                switch AuthFlowReducer.handleAuthResponse(normalizedServerUrl: normalizedUrl, auth: auth) {
                case let .authenticated(session):
                    phoneState = PhoneAuthReducer.reset(providers: providers.phone)
                    gateState = AuthGateState()
                    onAuthenticated(session)
                case let .requireAgeGate(nextGate):
                    gateState = nextGate
                }
            case let .failure(err):
                if isBenignCancellationError(err) { return }
                phoneState = PhoneAuthReducer.applyOtpError(
                    phoneState,
                    error: err,
                    fallback: "Verification failed. Please check your code and try again.",
                    now: Date()
                )
            }
        }
    }

    private func submitSocialSignIn(_ action: @escaping (_ normalizedUrl: String) async throws -> AuthResponse) {
        guard let normalizedUrl = validateServerUrl() else { return }
        Task {
            gateState = AuthGateState(loading: true, errorMessage: nil)
            do {
                let auth = try await action(normalizedUrl)
                switch AuthFlowReducer.handleAuthResponse(normalizedServerUrl: normalizedUrl, auth: auth) {
                case let .authenticated(session):
                    gateState = AuthGateState()
                    onAuthenticated(session)
                case let .requireAgeGate(nextGate):
                    gateState = nextGate
                }
            } catch SocialAuthError.cancelled {
                gateState = AuthGateState(loading: false, errorMessage: nil)
            } catch {
                let msg = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                gateState = AuthGateState(
                    loading: false,
                    errorMessage: msg.isEmpty ? "Sign-in failed. Please try again." : msg
                )
            }
        }
    }

    private func validateServerUrl() -> String? {
        switch api.normalizeAndValidateServerUrl(serverUrl) {
        case let .success(normalized):
            serverUrl = normalized
            serverUrlError = nil
            onServerUrlChanged(normalized)
            return normalized
        case let .failure(err):
            serverUrlError = err.userFriendlyMessage(fallback: "Invalid server URL")
            return nil
        }
    }

    private func validateDisplayName() -> String? {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            displayNameError = "Nickname must be 1–32 characters"
            return nil
        }
        if trimmed.count > 32 {
            displayNameError = "Nickname must be at most 32 characters"
            return nil
        }
        displayNameError = nil
        return trimmed
    }

    private func submitDevSignIn() {
        guard let validName = validateDisplayName() else { return }
        guard let normalizedUrl = validateServerUrl() else { return }

        Task {
            gateState = AuthGateState(loading: true, errorMessage: nil)
            let res = await api.devSignIn(baseUrl: normalizedUrl, displayName: validName)
            switch res {
            case let .success(auth):
                switch AuthFlowReducer.handleAuthResponse(normalizedServerUrl: normalizedUrl, auth: auth) {
                case let .authenticated(session):
                    gateState = AuthGateState()
                    onAuthenticated(session)
                case let .requireAgeGate(nextGate):
                    gateState = nextGate
                }
            case let .failure(err):
                gateState = AuthGateState(
                    loading: false,
                    errorMessage: err.userFriendlyMessage(fallback: "Dev sign-in failed")
                )
            }
        }
    }
}

private struct AgeVerificationSheet: View {
    let gateState: AuthGateState
    var ageGateCopy: String = RemoteConfig.default.auth.ageGateCopy
    var termsUrlString: String = RemoteConfig.default.urls.termsUrl
    var privacyUrlString: String = RemoteConfig.default.urls.privacyUrl
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Spacer().frame(height: 8)

            ZStack {
                Circle()
                    .fill(PokerColors.goldSoft)
                    .frame(width: 60, height: 60)
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 28))
                    .foregroundColor(PokerColors.gold)
            }

            Text("18+ Age & Terms Confirmation")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(PokerColors.textPrimary)

            Text(ageGateCopy)
                .font(.system(size: 14))
                .foregroundColor(PokerColors.textMuted)
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                if let termsUrl = URL(string: termsUrlString) {
                    Link("Terms of Service", destination: termsUrl)
                }
                Text("•")
                    .foregroundColor(PokerColors.textMuted)
                if let privacyUrl = URL(string: privacyUrlString) {
                    Link("Privacy Policy", destination: privacyUrl)
                }
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(PokerColors.gold)

            if let err = gateState.ageDialogError {
                Text(err)
                    .font(.system(size: 13))
                    .foregroundColor(PokerColors.errorTint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(PokerColors.crimsonFold.opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            Spacer()

            PokerHairlineDivider()

            VStack(spacing: 10) {
                PokerPrimaryButton(
                    gateState.loading ? "Confirming..." : "I am 18 or older",
                    isLoading: gateState.loading,
                    action: onConfirm
                )
                .accessibilityIdentifier("auth_age_confirm_btn")

                Button("Cancel", action: onCancel)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(PokerColors.textMuted)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .disabled(gateState.loading)
            }
        }
        .padding(24)
        .background(PokerColors.sheetBg.ignoresSafeArea())
        .presentationDetents([.medium])
        .pokerSheetChrome()
        .interactiveDismissDisabled(gateState.loading)
    }
}
