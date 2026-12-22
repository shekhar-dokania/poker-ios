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
            HStack(spacing: 12) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(PokerColors.textPrimary)
                        .frame(width: 36, height: 36)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Support & Grievance")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                    #if DEBUG
                    Text("Compliance & reporting • \(ServerEnvironment.shortLabel(session.serverUrl))")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                    #else
                    Text("Compliance & reporting")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)
                    #endif
                }
                Spacer()
                ActiveServerTag(serverUrl: session.serverUrl)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(PokerColors.surfaceDark)

            Divider().overlay(PokerColors.surfaceElevated)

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
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(PokerColors.signalGood)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Grievance Submitted")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(PokerColors.signalGood)
                    Text("Report Submitted")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                }
            }

            Text("Your report has been logged for review under category \"\(selectedCategory)\".")
                .font(.system(size: 14))
                .foregroundColor(PokerColors.textPrimary)

            HStack(spacing: 10) {
                Button {
                    submittedTicketId = nil
                    subject = ""
                    description = ""
                    errorMessage = nil
                } label: {
                    Text("Submit Another")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PokerColors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(PokerColors.surfaceDark)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(PokerColors.textMuted.opacity(0.3), lineWidth: 1)
                        )
                }

                Button(action: onBack) {
                    Text("Done")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(PokerColors.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(20)
        .background(PokerColors.feltEdge)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(PokerColors.signalGood.opacity(0.6), lineWidth: 1)
        )
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Category")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(PokerColors.gold)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], spacing: 8) {
                ForEach(remoteConfig.limits.grievanceCategories) { category in
                    let selected = selectedCategory == category.id
                    Button {
                        selectedCategory = category.id
                    } label: {
                        Text(category.label)
                            .font(.system(size: 13, weight: selected ? .bold : .medium))
                            .foregroundColor(selected ? PokerColors.onGold : PokerColors.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(selected ? PokerColors.gold : PokerColors.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Subject")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(PokerColors.textMuted)
                    Spacer()
                    Text("\(subject.trimmingCharacters(in: .whitespacesAndNewlines).count)/\(maxSubjectLen)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(PokerColors.textMuted)
                }
                TextField("Brief summary of the issue", text: $subject)
                    .font(.system(size: 14))
                    .foregroundColor(PokerColors.textPrimary)
                    .padding(12)
                    .background(PokerColors.deepBg)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                    )
                    .onChange(of: subject) { _, newValue in
                        if newValue.count > maxSubjectLen {
                            subject = String(newValue.prefix(maxSubjectLen))
                        }
                        errorMessage = nil
                    }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Description")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(PokerColors.textMuted)
                    Spacer()
                    Text("\(description.trimmingCharacters(in: .whitespacesAndNewlines).count)/\(maxDescriptionLen)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(PokerColors.textMuted)
                }
                ZStack(alignment: .topLeading) {
                    if description.isEmpty {
                        Text("Include table code, hand ID, or details...")
                            .font(.system(size: 14))
                            .foregroundColor(PokerColors.textMuted.opacity(0.6))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 14)
                    }
                    TextEditor(text: $description)
                        .font(.system(size: 14))
                        .foregroundColor(PokerColors.textPrimary)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 130, maxHeight: 220)
                        .padding(8)
                        .onChange(of: description) { _, newValue in
                            if newValue.count > maxDescriptionLen {
                                description = String(newValue.prefix(maxDescriptionLen))
                            }
                            errorMessage = nil
                        }
                }
                .background(PokerColors.deepBg)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                )
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 13))
                    .foregroundColor(PokerColors.errorTint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(PokerColors.crimsonFold.opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            Button {
                submit()
            } label: {
                HStack(spacing: 8) {
                    if submitting {
                        ProgressView()
                            .tint(PokerColors.onGold)
                        Text("Submitting...")
                            .font(.system(size: 15, weight: .bold))
                    } else {
                        Text("Submit Report")
                            .font(.system(size: 15, weight: .bold))
                    }
                }
                .foregroundColor(PokerColors.onGold)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(PokerColors.gold)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .disabled(submitting)
        }
        .padding(16)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
        )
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
