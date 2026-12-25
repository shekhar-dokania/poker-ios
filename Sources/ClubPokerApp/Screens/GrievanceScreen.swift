import ClubPokerCore
import SwiftUI

private let grievanceCategories = [
    "Gameplay",
    "Billing",
    "Moderation",
    "Account",
    "Other",
]

private let maxSubjectLen = 120
private let maxDescriptionLen = 2000

struct GrievanceScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let initialCategory: String
    let onBack: () -> Void
    let remoteConfig: RemoteConfig

    @State private var selectedCategory: String
    @State private var subject: String = ""
    @State private var description: String = ""
    @State private var submitting: Bool = false
    @State private var errorMessage: String?
    @State private var submittedTicketId: Int64?

    init(
        api: PokerApiClient,
        session: UserSession,
        initialCategory: String = "Gameplay",
        onBack: @escaping () -> Void,
        remoteConfig: RemoteConfig = .default
    ) {
        self.api = api
        self.session = session
        self.initialCategory = initialCategory
        self.onBack = onBack
        self.remoteConfig = remoteConfig
        let cats = remoteConfig.limits.grievanceCategories
        let normalized = cats.first {
            $0.id.caseInsensitiveCompare(initialCategory.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
        }?.id ?? cats.first?.id ?? "Gameplay"
        _selectedCategory = State(initialValue: normalized)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Bar
            HStack(spacing: 10) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(PokerColors.textPrimary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Support & Grievance")
                        .font(PokerTypography.titleMedium)
                        .foregroundColor(PokerColors.textPrimary)
                    #if DEBUG
                    Text("Compliance & reporting • \(ServerEnvironment.shortLabel(session.serverUrl))")
                        .font(PokerTypography.labelSmall)
                        .foregroundColor(PokerColors.textMuted)
                    #else
                    Text("Compliance & reporting")
                        .font(PokerTypography.labelSmall)
                        .foregroundColor(PokerColors.textMuted)
                    #endif
                }
                Spacer()
                ActiveServerTag(serverUrl: session.serverUrl)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PokerColors.surfaceDark)

            PokerHairlineDivider()

            if let errorMessage {
                TopMessageBannerView(
                    message: errorMessage,
                    tone: .error,
                    onDismiss: { self.errorMessage = nil }
                )
                .frame(maxWidth: 680)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            ScrollView {
                VStack(spacing: 14) {
                    if let ticketId = submittedTicketId {
                        confirmationCard(ticketId: ticketId)
                    } else {
                        formCard
                    }
                }
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
    }

    private func confirmationCard(ticketId: Int64) -> some View {
        PokerSurfaceCard(accentBorder: true, cornerRadius: 18, padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 26))
                        .foregroundColor(PokerColors.signalGood)
                        .frame(width: 44, height: 44)
                        .background(PokerColors.emeraldAction.opacity(0.24), in: Circle())
                        .overlay(Circle().strokeBorder(PokerColors.borderEmerald, lineWidth: 1))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Grievance Submitted")
                            .font(PokerTypography.titleLarge)
                            .foregroundColor(PokerColors.signalGood)
                        Text("Report Submitted")
                            .font(PokerTypography.titleMedium)
                            .foregroundColor(PokerColors.goldBright)
                    }
                }

                HStack(spacing: 8) {
                    PokerStatusPill(text: selectedCategory, tone: .gold, systemImage: "tag.fill")
                    PokerStatusPill(text: "Ticket #\(ticketId)", tone: .live, leadingDot: true)
                }

                Text("Your report has been logged for review under category \"\(selectedCategory)\".")
                    .font(PokerTypography.bodyMedium)
                    .foregroundColor(PokerColors.textPrimary)

                PokerHairlineDivider(color: PokerColors.borderGold.opacity(0.24))

                HStack(spacing: 10) {
                    PokerSecondaryButton("Submit Another") {
                        submittedTicketId = nil
                        subject = ""
                        description = ""
                        errorMessage = nil
                    }

                    PokerPrimaryButton("Done", action: onBack)
                }
            }
        }
    }

    private var formCard: some View {
        let subjectCount = subject.trimmingCharacters(in: .whitespacesAndNewlines).count
        let descriptionCount = description.trimmingCharacters(in: .whitespacesAndNewlines).count

        return PokerSurfaceCard(cornerRadius: 16, padding: 16) {
            VStack(alignment: .leading, spacing: 16) {
                PokerSectionHeader(title: "Submit a Report", systemImage: "doc.text.fill")

                VStack(alignment: .leading, spacing: 8) {
                    Text("Category")
                        .font(PokerTypography.labelMedium)
                        .foregroundColor(PokerColors.goldBright)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                        ForEach(remoteConfig.limits.grievanceCategories) { category in
                            let selected = selectedCategory == category.id
                            let chipShape = RoundedRectangle(cornerRadius: 11, style: .continuous)
                            Button {
                                selectedCategory = category.id
                            } label: {
                                Text(category.label)
                                    .font(.system(size: 13, weight: selected ? .bold : .medium))
                                    .foregroundColor(selected ? PokerColors.onGold : PokerColors.textPrimary)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .padding(.horizontal, 8)
                                    .background(selected ? PokerColors.gold : PokerColors.deepBg.opacity(0.55), in: chipShape)
                                    .overlay(
                                        chipShape.strokeBorder(selected ? PokerColors.goldBright : PokerColors.borderSubtle, lineWidth: 1)
                                    )
                                    .contentShape(chipShape)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Subject")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        Spacer()
                        Text("\(subjectCount)/\(maxSubjectLen)")
                            .font(.system(size: 11, design: .monospaced).monospacedDigit())
                            .foregroundColor(subjectCount >= maxSubjectLen ? PokerColors.signalFair : PokerColors.textMuted)
                    }
                    TextField("Brief summary of the issue", text: $subject)
                        .font(.system(size: 14))
                        .foregroundColor(PokerColors.textPrimary)
                        .frame(minHeight: 26)
                        .pokerTextFieldChrome(isError: errorMessage != nil && subjectCount == 0)
                        .onChange(of: subject) { _, newValue in
                            if newValue.count > maxSubjectLen {
                                subject = String(newValue.prefix(maxSubjectLen))
                            }
                            errorMessage = nil
                        }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Description")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        Spacer()
                        Text("\(descriptionCount)/\(maxDescriptionLen)")
                            .font(.system(size: 11, design: .monospaced).monospacedDigit())
                            .foregroundColor(descriptionCount >= maxDescriptionLen ? PokerColors.signalFair : PokerColors.textMuted)
                    }
                    ZStack(alignment: .topLeading) {
                        if description.isEmpty {
                            Text("Include table code, hand ID, or details...")
                                .font(.system(size: 14))
                                .foregroundColor(PokerColors.textMuted.opacity(0.6))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 14)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $description)
                            .font(.system(size: 14))
                            .foregroundColor(PokerColors.textPrimary)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 136, maxHeight: 220)
                            .padding(8)
                            .onChange(of: description) { _, newValue in
                                if newValue.count > maxDescriptionLen {
                                    description = String(newValue.prefix(maxDescriptionLen))
                                }
                                errorMessage = nil
                            }
                    }
                    .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                (errorMessage != nil && descriptionCount == 0) ? PokerColors.errorTint : PokerColors.borderSubtle,
                                lineWidth: 1
                            )
                    )
                }

                PokerPrimaryButton(
                    submitting ? "Submitting..." : "Submit Report",
                    systemImage: "paperplane.fill",
                    isLoading: submitting,
                    isDisabled: submitting
                ) {
                    submit()
                }
            }
        }
    }

    private func submit() {
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDesc = description.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanSubject.isEmpty {
            errorMessage = "Subject is required (1-\(maxSubjectLen) characters)."
            return
        }
        if cleanSubject.count > maxSubjectLen {
            errorMessage = "Subject cannot exceed \(maxSubjectLen) characters."
            return
        }
        if cleanDesc.isEmpty {
            errorMessage = "Description is required (1-\(maxDescriptionLen) characters)."
            return
        }
        if cleanDesc.count > maxDescriptionLen {
            errorMessage = "Description cannot exceed \(maxDescriptionLen) characters."
            return
        }

        Task {
            submitting = true
            errorMessage = nil
            let res = await api.submitGrievance(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                category: selectedCategory,
                subject: cleanSubject,
                description: cleanDesc
            )
            submitting = false
            switch res {
            case let .success(receipt):
                submittedTicketId = receipt.ticketId
                let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
                Task.detached {
                    _ = await api.submitDiagnosticReport(
                        serverUrl: session.serverUrl,
                        token: session.accessToken,
                        summary: "[\(selectedCategory)] \(cleanSubject) (#\(receipt.ticketId))",
                        appVersion: appVersion
                    )
                }
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Failed to submit grievance")
            }
        }
    }
}
