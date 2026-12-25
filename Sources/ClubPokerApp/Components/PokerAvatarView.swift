import ClubPokerCore
import SwiftUI

struct PokerAvatarBadge: View {
    let avatarId: String?
    let displayName: String
    let size: CGFloat
    let fallbackText: String?
    let borderColor: Color?
    let borderWidth: CGFloat
    let bgFallback: Color
    let initialColor: Color

    init(
        avatarId: String?,
        displayName: String,
        size: CGFloat,
        fallbackText: String? = nil,
        borderColor: Color? = nil,
        borderWidth: CGFloat = 1.5,
        bgFallback: Color = Color(hex: 0xFF132C24),
        initialColor: Color = PokerColors.textPrimary
    ) {
        self.avatarId = avatarId
        self.displayName = displayName
        self.size = size
        self.fallbackText = fallbackText
        self.borderColor = borderColor
        self.borderWidth = borderWidth
        self.bgFallback = bgFallback
        self.initialColor = initialColor
    }

    var body: some View {
        let preset = PokerAvatarCatalog.find(avatarId)
        let effectiveBorder = borderColor ?? preset?.accentRim.opacity(0.8) ?? PokerColors.borderEmerald

        ZStack {
            if let preset {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [preset.bgStart, preset.bgEnd],
                            center: .center,
                            startRadius: 0,
                            endRadius: size * 0.55
                        )
                    )
                Circle()
                    .strokeBorder(PokerColors.borderSubtle, lineWidth: 0.75)
                    .padding(2.5)
                Text(preset.glyph)
                    .font(.system(size: min(44, max(13, size * 0.54))))
                    .minimumScaleFactor(0.7)
            } else {
                Circle()
                    .fill(bgFallback)
                let rawInitials = (fallbackText ?? String(displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2)).uppercased())
                let initials = rawInitials.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "?" : rawInitials
                Text(initials)
                    .font(.system(size: min(24, max(10, size * 0.34)), weight: .bold))
                    .foregroundColor(initialColor)
                    .lineLimit(1)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle()
                .strokeBorder(effectiveBorder, lineWidth: borderWidth)
        )
    }
}

struct PokerAvatarPickerSheet: View {
    let currentAvatarId: String?
    let displayName: String
    let onSave: (String, String?) async -> Result<UserProfileUpdateResult, Error>
    let onCheckDisplayName: ((String) async -> Result<DisplayNameCheckResponse, Error>)?
    let onDeleteAccount: (() async -> Result<Void, Error>)?
    let onDismiss: () -> Void

    @State private var editedName: String
    @State private var selectedId: String?
    @State private var saving: Bool = false
    @State private var deleting: Bool = false
    @State private var showDeleteConfirm: Bool = false
    @State private var errorMessage: String?
    @State private var nameCheck: DisplayNameCheckResponse?
    @State private var checkingName: Bool = false
    @State private var serverSuggestions: [String] = []
    @FocusState private var isNameFocused: Bool

    init(
        currentAvatarId: String?,
        displayName: String,
        onSave: @escaping (String, String?) async -> Result<UserProfileUpdateResult, Error>,
        onCheckDisplayName: ((String) async -> Result<DisplayNameCheckResponse, Error>)? = nil,
        onDeleteAccount: (() async -> Result<Void, Error>)? = nil,
        onDismiss: @escaping () -> Void
    ) {
        self.currentAvatarId = currentAvatarId
        self.displayName = displayName
        self.onSave = onSave
        self.onCheckDisplayName = onCheckDisplayName
        self.onDeleteAccount = onDeleteAccount
        self.onDismiss = onDismiss
        _editedName = State(initialValue: String(displayName.prefix(24)))
        _selectedId = State(initialValue: PokerAvatarCatalog.find(currentAvatarId)?.id)
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        let trimmedName = editedName.trimmingCharacters(in: .whitespacesAndNewlines)
        let nameValid = trimmedName.count >= 2 && trimmedName.count <= 24
        let nameChanged = trimmedName.caseInsensitiveCompare(displayName.trimmingCharacters(in: .whitespacesAndNewlines)) != .orderedSame
        let effectivePreviewName = trimmedName.isEmpty ? "Player" : trimmedName
        let chipSuggestions = Array(((nameCheck?.suggestions.isEmpty == false ? nameCheck?.suggestions : nil) ?? serverSuggestions).prefix(3))

        return VStack(spacing: 0) {
            SheetHeaderBar(
                title: "Edit Name & Avatar",
                doneDisabled: saving || deleting
            ) {
                if !saving && !deleting { onDismiss() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Header + Live Preview
                    HStack(spacing: 14) {
                        PokerAvatarBadge(
                            avatarId: selectedId,
                            displayName: effectivePreviewName,
                            size: 64,
                            borderColor: PokerColors.gold,
                            borderWidth: 2
                        )
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Edit Name & Avatar")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(PokerColors.textPrimary)
                            let initialsPreview = String(effectivePreviewName.prefix(2)).uppercased()
                            let presetName = PokerAvatarCatalog.find(selectedId)?.label ?? "Initials (\(initialsPreview.isEmpty ? "?" : initialsPreview))"
                            Text("\(effectivePreviewName) • \(presetName)")
                                .font(.system(size: 13))
                                .foregroundColor(PokerColors.gold)
                                .lineLimit(1)
                        }
                        Spacer()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Display Name")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        TextField("Enter your display name", text: $editedName)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled(true)
                            .submitLabel(.done)
                            .focused($isNameFocused)
                            .onSubmit {
                                isNameFocused = false
                            }
                            .onChange(of: isNameFocused) { _, focused in
                                if !focused {
                                    editedName = editedName.trimmingCharacters(in: .whitespacesAndNewlines)
                                }
                            }
                            .disabled(saving)
                            .onChange(of: editedName) { _, newValue in
                                if newValue.count > 24 {
                                    editedName = String(newValue.prefix(24))
                                }
                                errorMessage = nil
                                serverSuggestions = []
                            }
                            .task(id: trimmedName) {
                                guard let onCheckDisplayName, nameValid, nameChanged else {
                                    nameCheck = nil
                                    checkingName = false
                                    return
                                }
                                checkingName = true
                                try? await Task.sleep(nanoseconds: 350_000_000)
                                if Task.isCancelled { return }
                                let res = await onCheckDisplayName(trimmedName)
                                if Task.isCancelled { return }
                                if case let .success(chk) = res {
                                    nameCheck = chk
                                    if !chk.suggestions.isEmpty {
                                        serverSuggestions = chk.suggestions
                                    }
                                } else {
                                    nameCheck = nil
                                }
                                checkingName = false
                            }
                            .foregroundColor(PokerColors.textPrimary)
                            .pokerTextFieldChrome(isError: !(nameValid && (nameCheck?.available ?? true)))
                        let statusText: String = {
                            if !nameValid { return "Enter 2 to 24 characters" }
                            if checkingName { return "Checking availability… (\(trimmedName.count)/24)" }
                            if let chk = nameCheck {
                                return chk.available ? "Available (\(trimmedName.count)/24)" : (chk.reason ?? "Unavailable")
                            }
                            return "\(trimmedName.count)/24 • Unique globally across Ace Kicker"
                        }()
                        let statusColor: Color = {
                            if !nameValid { return PokerColors.errorTint }
                            if let chk = nameCheck {
                                return chk.available ? PokerColors.signalGood : PokerColors.errorTint
                            }
                            return PokerColors.textMuted
                        }()
                        Text(statusText)
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundColor(statusColor)

                        if !chipSuggestions.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    Text("Try:")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(PokerColors.textMuted)
                                    ForEach(chipSuggestions, id: \.self) { suggestion in
                                        Button {
                                            editedName = String(suggestion.prefix(24))
                                            errorMessage = nil
                                        } label: {
                                            Text(suggestion)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundColor(PokerColors.gold)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(PokerColors.gold.opacity(0.14), in: Capsule())
                                                .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.5), lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(saving)
                                    }
                                }
                            }
                            .padding(.top, 2)
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 13))
                            .foregroundColor(PokerColors.errorTint)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PokerColors.crimsonFold.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    // 4-column grid of all 16 presets
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(PokerAvatarCatalog.presets) { preset in
                            let isSelected = selectedId == preset.id
                            Button {
                                if !saving {
                                    selectedId = preset.id
                                }
                            } label: {
                                VStack(spacing: 4) {
                                    ZStack(alignment: .bottomTrailing) {
                                        PokerAvatarBadge(
                                            avatarId: preset.id,
                                            displayName: displayName,
                                            size: 46,
                                            borderColor: isSelected ? PokerColors.gold : preset.accentRim.opacity(0.65)
                                        )
                                        if isSelected {
                                            ZStack {
                                                Circle()
                                                    .fill(PokerColors.gold)
                                                    .frame(width: 16, height: 16)
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 9, weight: .bold))
                                                    .foregroundColor(PokerColors.onGold)
                                            }
                                        }
                                    }
                                    Text(preset.label)
                                        .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                                        .foregroundColor(isSelected ? PokerColors.gold : PokerColors.textMuted)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 4)
                                .background(
                                    isSelected ? PokerColors.gold.opacity(0.14) : PokerColors.cardGradientBottom,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? PokerColors.borderGold : PokerColors.borderSubtle,
                                            lineWidth: isSelected ? 1.5 : 1
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(saving)
                        }
                    }

                    // Footer actions: Use Initials + Save
                    HStack(spacing: 10) {
                        PokerSecondaryButton(
                            "Use Initials",
                            isDisabled: saving || selectedId == nil,
                            accentColor: selectedId == nil ? PokerColors.textMuted : PokerColors.textPrimary
                        ) {
                            selectedId = nil
                        }

                        PokerPrimaryButton(
                            "Save Profile",
                            isLoading: saving,
                            isDisabled: deleting || !nameValid
                        ) {
                            isNameFocused = false
                            guard nameValid else {
                                errorMessage = "Display name must be 2 to 24 characters."
                                return
                            }
                            Task {
                                saving = true
                                errorMessage = nil
                                let res = await onSave(trimmedName, selectedId)
                                saving = false
                                switch res {
                                case .success:
                                    onDismiss()
                                case let .failure(err):
                                    errorMessage = err.userFriendlyMessage(fallback: "Failed to save profile")
                                    if let apiErr = err as? PokerApiError, !apiErr.suggestions.isEmpty {
                                        serverSuggestions = apiErr.suggestions
                                    }
                                }
                            }
                        }
                    }

                    if let onDeleteAccount {
                        PokerHairlineDivider()
                            .padding(.top, 6)

                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            HStack(spacing: 8) {
                                if deleting {
                                    ProgressView()
                                        .tint(PokerColors.errorTint)
                                } else {
                                    Image(systemName: "trash")
                                        .font(.system(size: 14, weight: .semibold))
                                    Text("Delete Account")
                                        .font(.system(size: 14, weight: .semibold))
                                }
                            }
                            .foregroundColor(PokerColors.errorTint)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(PokerColors.crimsonFold.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(PokerColors.crimsonFold.opacity(0.45), lineWidth: 1)
                            )
                        }
                        .disabled(saving || deleting)
                        .alert("Delete Account?", isPresented: $showDeleteConfirm) {
                            Button("Cancel", role: .cancel) {}
                            Button("Delete Permanently", role: .destructive) {
                                Task {
                                    deleting = true
                                    errorMessage = nil
                                    let res = await onDeleteAccount()
                                    deleting = false
                                    switch res {
                                    case .success:
                                        onDismiss()
                                    case let .failure(err):
                                        errorMessage = err.userFriendlyMessage(fallback: "Failed to delete account")
                                    }
                                }
                            }
                        } message: {
                            Text("This permanently deactivates your account, deletes your email, Google/Apple sign-in links, avatar, and push tokens, and signs you out immediately. Your display name may remain visible on past club ledgers and hand histories. This action cannot be undone.")
                        }
                    }
                }
                .padding(20)
                .dismissKeyboardOnTap()
            }
            .scrollDismissesKeyboard(.immediately)
            .keyboardDoneToolbar()
            .background(PokerColors.sheetBg.ignoresSafeArea())
        }
        .presentationDetents([.large])
        .pokerSheetChrome()
        .interactiveDismissDisabled(saving || deleting)
    }
}
