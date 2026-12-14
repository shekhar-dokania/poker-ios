import ClubPokerCore
import SwiftUI

private func presetDotColor(for preset: ServerPreset) -> Color {
    switch preset {
    case .fly:
        return Color(hex: 0xA78BFA)
    case .flySandbox:
        return PokerColors.signalFair
    case .local:
        return PokerColors.signalGood
    case .lan:
        return Color(hex: 0x34D399)
    case .custom:
        return Color(hex: 0x60A5FA)
    }
}

struct ActiveServerPill: View {
    let serverUrl: String
    var showSwapIcon: Bool = true
    var onTap: (() -> Void)? = nil

    var body: some View {
        let preset = ServerEnvironment.presetFor(serverUrl)
        let label = ServerEnvironment.shortLabel(serverUrl)
        let dotColor = presetDotColor(for: preset)

        let content = HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(PokerColors.textPrimary)
                .lineLimit(1)
            if showSwapIcon && onTap != nil {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(PokerColors.gold)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(PokerColors.surfaceElevated)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(PokerColors.goldSoft, lineWidth: 1)
        )

        if let onTap {
            Button(action: onTap) {
                content
            }
            .buttonStyle(.plain)
        } else {
            content
        }
    }
}

struct ActiveServerTag: View {
    let serverUrl: String

    var body: some View {
        #if DEBUG
        let preset = ServerEnvironment.presetFor(serverUrl)
        let label = ServerEnvironment.shortLabel(serverUrl)
        let dotColor = presetDotColor(for: preset)

        HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(PokerColors.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(PokerColors.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(PokerColors.goldSoft.opacity(0.6), lineWidth: 1)
        )
        #else
        EmptyView()
        #endif
    }
}

struct ServerEnvironmentPickerView: View {
    let title: String
    let subtitle: String?
    let confirmLabel: String
    let initialServerUrl: String
    let onConfirm: (String) -> Void
    let onDismiss: () -> Void

    @State private var candidateUrl: String
    @State private var selectedPreset: ServerPreset
    @State private var urlError: String?

    init(
        title: String = "Server Environment",
        subtitle: String? = nil,
        confirmLabel: String = "Apply Server",
        initialServerUrl: String,
        onConfirm: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.confirmLabel = confirmLabel
        self.initialServerUrl = initialServerUrl
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        _candidateUrl = State(initialValue: initialServerUrl)
        _selectedPreset = State(initialValue: ServerEnvironment.presetFor(initialServerUrl))
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Current: \(ServerEnvironment.shortLabel(initialServerUrl)) (\(initialServerUrl))")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(PokerColors.gold)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 13))
                            .foregroundColor(PokerColors.textMuted)
                    }
                }

                // Presets: .fly, .local, .lan, .custom
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                    spacing: 8
                ) {
                    ForEach(ServerPreset.allCases, id: \.self) { preset in
                        let isSelected = selectedPreset == preset
                        Button {
                            selectedPreset = preset
                            urlError = nil
                            if let presetUrl = preset.url {
                                candidateUrl = presetUrl
                            } else if ServerEnvironment.presetFor(candidateUrl) != .custom {
                                candidateUrl = ""
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(PokerColors.gold)
                                }
                                Text(preset.label)
                                    .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                                    .foregroundColor(isSelected ? PokerColors.gold : PokerColors.textPrimary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 6)
                            .background(isSelected ? PokerColors.goldSoft : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(
                                        isSelected ? PokerColors.gold : PokerColors.surfaceElevated,
                                        lineWidth: isSelected ? 1.5 : 1
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Server URL")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(PokerColors.textMuted)

                    TextField("http://127.0.0.1:8443", text: $candidateUrl)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundColor(PokerColors.textPrimary)
                        .padding(12)
                        .background(PokerColors.deepBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(
                                    urlError != nil ? PokerColors.crimsonFold : PokerColors.surfaceElevated,
                                    lineWidth: 1
                                )
                        )
                        .onChange(of: candidateUrl) { _, newValue in
                            let detected = ServerEnvironment.presetFor(newValue)
                            if detected != .custom {
                                selectedPreset = detected
                            } else {
                                selectedPreset = .custom
                            }
                            if urlError != nil {
                                if case let .failure(err) = ServerEnvironment.normalizeAndValidateServerUrl(newValue) {
                                    urlError = err.localizedDescription
                                } else {
                                    urlError = nil
                                }
                            }
                        }

                    if let urlError {
                        Text(urlError)
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.errorTint)
                    } else {
                        Text("Fly.io Sandbox, Localhost (127.0.0.1:8443), Mac LAN Wi-Fi, or custom HTTP/HTTPS endpoint.")
                            .font(.system(size: 11))
                            .foregroundColor(PokerColors.textMuted)
                    }
                }

                Spacer()

                Button {
                    switch ServerEnvironment.normalizeAndValidateServerUrl(candidateUrl) {
                    case let .success(normalized):
                        urlError = nil
                        onConfirm(normalized)
                    case let .failure(err):
                        urlError = err.localizedDescription
                    }
                } label: {
                    Text(confirmLabel)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(PokerColors.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(20)
            .background(PokerColors.surfaceDark.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onDismiss()
                    }
                    .foregroundColor(PokerColors.textMuted)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
