import ClubPokerCore
import SwiftUI
import UIKit

private let clubMinBuyinFloor: Int64 = 20
private let clubMaxBuyinCeiling: Int64 = 2_000_000

struct ClubsScreen: View {
    let api: PokerApiClient
    let session: UserSession
    let sessionStore: SessionStore
    let userPrefs: UserPreferencesStore
    let remoteConfig: RemoteConfig
    let initialInviteCode: String?
    let unreadNotificationsCount: Int
    let onOpenNotifications: () -> Void
    let onConsumeInviteCode: () -> Void
    let onSelectClub: (ClubSummary) -> Void
    let onOpenClubTable: (_ tableId: Int64, _ tableName: String) -> Void
    let onBack: () -> Void

    @State private var clubs: [ClubSummary]
    @State private var liveTableCounts: [Int64: Int] = [:]
    @State private var loading: Bool = false
    @State private var searchQuery: String = ""
    @State private var errorMessage: String?
    @State private var statusNotice: String?

    @State private var showCreateDialog: Bool = false
    @State private var showJoinDialog: Bool = false
    @State private var prefilledInviteCode: String?
    @State private var inviteDialogData: (club: ClubSummary, invite: ClubInviteResponse, autoApproveJoinRequests: Bool?)?

    init(
        api: PokerApiClient,
        session: UserSession,
        sessionStore: SessionStore,
        userPrefs: UserPreferencesStore,
        remoteConfig: RemoteConfig = .default,
        initialInviteCode: String? = nil,
        unreadNotificationsCount: Int = 0,
        onOpenNotifications: @escaping () -> Void = {},
        onConsumeInviteCode: @escaping () -> Void = {},
        onSelectClub: @escaping (ClubSummary) -> Void = { _ in },
        onOpenClubTable: @escaping (_ tableId: Int64, _ tableName: String) -> Void = { _, _ in },
        onBack: @escaping () -> Void
    ) {
        self.api = api
        self.session = session
        self.sessionStore = sessionStore
        self.userPrefs = userPrefs
        self.remoteConfig = remoteConfig
        self.initialInviteCode = initialInviteCode
        self.unreadNotificationsCount = unreadNotificationsCount
        self.onOpenNotifications = onOpenNotifications
        self.onConsumeInviteCode = onConsumeInviteCode
        self.onSelectClub = onSelectClub
        self.onOpenClubTable = onOpenClubTable
        self.onBack = onBack
        _clubs = State(initialValue: sessionStore.savedClubs(serverUrl: session.serverUrl))
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(PokerColors.surfaceElevated)

            if statusNotice != nil || errorMessage != nil {
                VStack(spacing: 6) {
                    if let statusNotice {
                        TopMessageBannerView(
                            message: statusNotice,
                            tone: .success,
                            onDismiss: { self.statusNotice = nil }
                        )
                    }
                    if let errorMessage {
                        TopMessageBannerView(
                            message: errorMessage,
                            tone: .error,
                            actionLabel: "Retry",
                            onAction: { Task { await refreshClubsAsync() } },
                            onDismiss: { self.errorMessage = nil }
                        )
                    }
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            ScrollView {
                LazyVStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Button {
                            showCreateDialog = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                Text("Create Club")
                                    .fontWeight(.bold)
                            }
                            .font(PokerTypography.bodyMedium)
                            .foregroundColor(PokerColors.onGold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(PokerColors.gold)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }

                        Button {
                            showJoinDialog = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "person.2.fill")
                                    .foregroundColor(PokerColors.gold)
                                Text("Join Club")
                                    .fontWeight(.semibold)
                                    .foregroundColor(PokerColors.textPrimary)
                            }
                            .font(PokerTypography.bodyMedium)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(PokerColors.surfaceDark)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                            )
                        }
                    }

                    if loading && clubs.isEmpty {
                        PokerStateCardView(
                            kind: .loading,
                            title: "Loading Clubs",
                            message: "Fetching your private clubs and live tables…"
                        )
                    } else if let errorMessage, clubs.isEmpty {
                        PokerStateCardView(
                            kind: .error,
                            title: "Couldn't Load Clubs",
                            message: errorMessage,
                            retryTitle: "Retry",
                            onRetry: { Task { await refreshClubsAsync() } }
                        )
                    } else if clubs.isEmpty {
                        PokerStateCardView(
                            kind: .empty,
                            title: "No Clubs Yet",
                            message: "Create your own private poker club or join an existing club using an invite link or code.",
                            systemImage: "person.3.fill",
                            ctaTitle: "Create Club",
                            onCta: { showCreateDialog = true }
                        )
                    } else {
                        if clubs.count > 5 {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 13))
                                    .foregroundColor(PokerColors.textMuted)
                                TextField("Search clubs…", text: $searchQuery)
                                    .font(.system(size: 14))
                                    .foregroundColor(PokerColors.textPrimary)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                if !searchQuery.isEmpty {
                                    Button {
                                        searchQuery = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 14))
                                            .foregroundColor(PokerColors.textMuted)
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(PokerColors.surfaceDark)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                            )
                        }

                        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                        let sortedFilteredClubs = clubs
                            .filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) }
                            .sorted { a, b in
                                let aLive = liveTableCounts[a.clubId] ?? 0
                                let bLive = liveTableCounts[b.clubId] ?? 0
                                if aLive != bLive { return aLive > bLive }
                                if a.isActive != b.isActive { return a.isActive && !b.isActive }
                                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
                            }

                        ForEach(sortedFilteredClubs, id: \.clubId) { club in
                            ClubSummaryCard(
                                club: club,
                                liveTableCount: liveTableCounts[club.clubId] ?? 0,
                                onOpenClub: {
                                    if club.isActive {
                                        onSelectClub(club)
                                    }
                                },
                                onInvite: {
                                    Task {
                                        errorMessage = nil
                                        async let inviteTask = api.createClubInvite(
                                            serverUrl: session.serverUrl,
                                            token: session.accessToken,
                                            clubId: club.clubId
                                        )
                                        async let settingsTask = api.getClubSettings(
                                            serverUrl: session.serverUrl,
                                            token: session.accessToken,
                                            clubId: club.clubId
                                        )
                                        let (res, settingsRes) = await (inviteTask, settingsTask)
                                        let autoApprove: Bool? = {
                                            if case let .success(s) = settingsRes {
                                                return s.autoApproveJoinRequests
                                            }
                                            return nil
                                        }()
                                        switch res {
                                        case let .success(inv):
                                            inviteDialogData = (club, inv, autoApprove)
                                        case let .failure(err):
                                            errorMessage = err.userFriendlyMessage(fallback: "Failed to create invite")
                                        }
                                    }
                                }
                            )
                        }
                    }

                    Spacer().frame(height: 16)
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
            .refreshable {
                await refreshClubsAsync()
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .task(id: "\(session.userId)|\(session.serverUrl)") {
            if let initialInviteCode, !initialInviteCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                prefilledInviteCode = initialInviteCode
                showJoinDialog = true
                onConsumeInviteCode()
            }
            await refreshClubsAsync()
        }
        .onChange(of: initialInviteCode) { _, newCode in
            if let newCode, !newCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                prefilledInviteCode = newCode
                showJoinDialog = true
                onConsumeInviteCode()
            }
        }
        .sheet(isPresented: $showCreateDialog) {
            CreateClubSheet(
                api: api,
                session: session,
                onDismiss: { showCreateDialog = false },
                onCreated: { created in
                    sessionStore.addSavedClub(created, serverUrl: session.serverUrl)
                    showCreateDialog = false
                    Task { await refreshClubsAsync() }
                }
            )
        }
        .sheet(isPresented: $showJoinDialog) {
            JoinClubSheet(
                api: api,
                session: session,
                initialCode: prefilledInviteCode,
                onDismiss: {
                    showJoinDialog = false
                    prefilledInviteCode = nil
                },
                onJoined: { joined in
                    showJoinDialog = false
                    prefilledInviteCode = nil
                    if joined.isPending {
                        statusNotice = "Join request sent to \(joined.name). Waiting for admin/manager approval."
                    } else {
                        statusNotice = "Joined \(joined.name)!"
                    }
                    Task { await refreshClubsAsync() }
                }
            )
        }
        .sheet(
            isPresented: Binding(
                get: { inviteDialogData != nil },
                set: { presented in
                    if !presented { inviteDialogData = nil }
                }
            )
        ) {
            if let pair = inviteDialogData {
                ClubInviteSheet(
                    clubName: pair.club.name,
                    invite: pair.invite,
                    autoApproveJoinRequests: pair.autoApproveJoinRequests,
                    onCopied: { msg in
                        statusNotice = msg
                        inviteDialogData = nil
                    },
                    onDismiss: { inviteDialogData = nil }
                )
            }
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 10) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                    .frame(width: 34, height: 34)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Private Clubs")
                    .font(PokerTypography.titleLarge)
                    .foregroundColor(PokerColors.textPrimary)
                #if DEBUG
                Text("Create, join & manage • \(ServerEnvironment.shortLabel(session.serverUrl))")
                    .font(PokerTypography.labelSmall)
                    .foregroundColor(PokerColors.textMuted)
                #else
                Text("Create, join & manage")
                    .font(PokerTypography.labelSmall)
                    .foregroundColor(PokerColors.textMuted)
                #endif
            }
            Spacer()
            ActiveServerTag(serverUrl: session.serverUrl)
            Button {
                Task { await refreshClubsAsync() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(PokerColors.textMuted)
                    .frame(width: 32, height: 32)
            }
            .disabled(loading)
            NotificationBellButtonView(
                unreadCount: unreadNotificationsCount,
                action: onOpenNotifications
            )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PokerColors.surfaceDark)
    }

    private func refreshClubsAsync() async {
        loading = true
        errorMessage = nil
        async let clubsTask = api.listClubs(serverUrl: session.serverUrl, token: session.accessToken)
        async let tablesTask = api.listActiveTables(baseUrl: session.serverUrl, authJwt: session.accessToken)

        let (clubsRes, tablesRes) = await (clubsTask, tablesTask)
        switch clubsRes {
        case let .success(remote):
            clubs = remote
            sessionStore.replaceSavedClubs(remote, serverUrl: session.serverUrl)
        case let .failure(err):
            clubs = sessionStore.savedClubs(serverUrl: session.serverUrl)
            if !isBenignCancellationError(err) {
                errorMessage = err.userFriendlyMessage(fallback: "Failed to load clubs")
            }
        }
        if case let .success(tables) = tablesRes {
            var counts: [Int64: Int] = [:]
            for t in tables {
                if let cid = t.clubId {
                    counts[cid, default: 0] += 1
                }
            }
            liveTableCounts = counts
        }
        loading = false
    }
}

private struct ClubSummaryCard: View {
    let club: ClubSummary
    let liveTableCount: Int
    let onOpenClub: () -> Void
    let onInvite: () -> Void

    var body: some View {
        let roleBg: Color = {
            if club.isPending { return Color(hex: 0xFBBF24).opacity(0.2) }
            if club.isOwner { return PokerColors.goldSoft }
            if club.isManager { return PokerColors.emeraldAction.opacity(0.2) }
            return PokerColors.surfaceElevated
        }()
        let roleFg: Color = {
            if club.isPending { return PokerColors.signalFair }
            if club.isOwner { return PokerColors.gold }
            if club.isManager { return PokerColors.signalGood }
            return PokerColors.textMuted
        }()
        let badgeLabel = club.isPending ? "Pending Approval" : (club.role.isEmpty ? "Member" : club.role)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button(action: onOpenClub) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(club.name)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(PokerColors.textPrimary)
                                .lineLimit(1)
                            Text(badgeLabel)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(roleFg)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(roleBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }

                        HStack(spacing: 8) {
                            if club.isActive {
                                Text(liveTableCount == 1 ? "1 Live Table" : "\(liveTableCount) Live Tables")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(liveTableCount > 0 ? PokerColors.signalGood : PokerColors.textMuted)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(liveTableCount > 0 ? PokerColors.emeraldAction.opacity(0.18) : PokerColors.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .disabled(!club.isActive)

                if club.isActive {
                    HStack(spacing: 4) {
                        if club.isAdminOrManager {
                            Button(action: onInvite) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 15))
                                    .foregroundColor(PokerColors.gold)
                                    .frame(width: 32, height: 32)
                            }
                            .accessibilityLabel("Invite to Club")
                        }
                        Button(action: onOpenClub) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                                .frame(width: 22, height: 32)
                        }
                    }
                }
            }

            if club.isPending {
                Text("Waiting for an admin or manager to approve your join request.")
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textMuted)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(
                    club.isPending ? PokerColors.signalFair.opacity(0.35) : PokerColors.surfaceElevated,
                    lineWidth: 1
                )
        )
    }
}

struct ClubInviteSheet: View {
    let clubName: String
    let invite: ClubInviteResponse
    var autoApproveJoinRequests: Bool? = nil
    let onCopied: (String) -> Void
    let onDismiss: () -> Void

    private var displayInviteUrl: String {
        canonicalShareBaseUrl(invite.inviteUrl)
    }

    private var shareBody: String {
        let approvalLine: String
        switch autoApproveJoinRequests {
        case true:
            approvalLine = "\n(Open the link to join immediately.)"
        case false:
            approvalLine = "\n(Your join request will be approved by the club admin/manager.)"
        case nil:
            approvalLine = ""
        }
        return """
        Join my private poker club "\(clubName)"!
        Invite Code: \(invite.clubCode)
        Link: \(displayInviteUrl)\(approvalLine)
        """
    }

    private var sheetSubtitle: String {
        switch autoApproveJoinRequests {
        case true:
            return "Share this code or invite link. Invited players join the club immediately."
        case false:
            return "Share this code or invite link. Invited players will submit a join request for admin/manager approval."
        case nil:
            return "Share this code or invite link to invite players to \(clubName)."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeaderBar(title: "Invite to \(clubName)", onDismiss: onDismiss)

            Text(sheetSubtitle)
                    .font(.system(size: 13))
                    .foregroundColor(PokerColors.textMuted)

                Text(invite.clubCode)
                    .font(.system(size: 26, weight: .heavy, design: .monospaced))
                    .foregroundColor(PokerColors.gold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(PokerColors.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(PokerColors.goldSoft, lineWidth: 1)
                    )

                Text(displayInviteUrl)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(PokerColors.textMuted)

                Spacer()

                HStack(spacing: 10) {
                    Button {
                        UIPasteboard.general.string = shareBody
                        onCopied("Copied invite code \(invite.clubCode)")
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "doc.on.doc")
                            Text("Copy")
                                .fontWeight(.semibold)
                        }
                        .font(.system(size: 14))
                        .foregroundColor(PokerColors.gold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(PokerColors.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    ShareLink(item: shareBody, subject: Text("Join \(clubName) on Ace Kicker")) {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.up")
                            Text("Share Link")
                                .fontWeight(.bold)
                        }
                        .font(.system(size: 14))
                        .foregroundColor(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(PokerColors.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(PokerColors.surfaceDark.ignoresSafeArea())
        .presentationDetents([.height(340), .medium])
    }
}

private struct CreateClubSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let onDismiss: () -> Void
    let onCreated: (ClubSummary) -> Void

    @State private var clubIdInput: String = String(Int64.random(in: 100_000...999_999))
    @State private var clubName: String = ""
    @State private var allowMembersToHost: Bool = false
    @State private var showLedgerToAll: Bool = false
    @State private var showMembersToAll: Bool = false
    @State private var autoApproveJoinRequests: Bool = false
    @State private var submitting: Bool = false
    @State private var errorMessage: String?

    init(
        api: PokerApiClient,
        session: UserSession,
        onDismiss: @escaping () -> Void,
        onCreated: @escaping (ClubSummary) -> Void
    ) {
        self.api = api
        self.session = session
        self.onDismiss = onDismiss
        self.onCreated = onCreated
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        fieldBlock(label: "Club Name (1–64 chars)", text: $clubName, keyboard: .default) { newVal in
                            if newVal.count > 64 { clubName = String(newVal.prefix(64)) }
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Club Settings")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                            VStack(spacing: 10) {
                                Toggle("Allow Members to Host Tables", isOn: $allowMembersToHost)
                                    .tint(PokerColors.gold)
                                Toggle("Allow Members to View Club Ledgers", isOn: $showLedgerToAll)
                                    .tint(PokerColors.gold)
                                Toggle("Show Members to All", isOn: $showMembersToAll)
                                    .tint(PokerColors.gold)
                                Toggle("Auto Approve Join Requests", isOn: $autoApproveJoinRequests)
                                    .tint(PokerColors.gold)
                            }
                            .font(.system(size: 13.5))
                            .foregroundColor(PokerColors.textPrimary)
                            .padding(12)
                            .background(PokerColors.deepBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                            )
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.system(size: 12))
                                .foregroundColor(PokerColors.errorTint)
                        }
                    }
                }

                Button {
                    submitCreate()
                } label: {
                    HStack {
                        if submitting { ProgressView().tint(PokerColors.onGold) }
                        Text(submitting ? "Creating..." : "Create Club")
                            .font(.system(size: 15, weight: .bold))
                    }
                    .foregroundColor(PokerColors.onGold)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(PokerColors.gold)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(submitting)
            }
            .padding(20)
            .background(PokerColors.surfaceDark.ignoresSafeArea())
            .navigationTitle("Create Private Club")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if !submitting { onDismiss() }
                    }
                    .foregroundColor(PokerColors.textMuted)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(submitting)
    }

    private func fieldBlock(
        label: String,
        text: Binding<String>,
        keyboard: UIKeyboardType,
        onChange: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(PokerColors.textMuted)
            TextField(label, text: text)
                .keyboardType(keyboard)
                .font(.system(size: 14))
                .foregroundColor(PokerColors.textPrimary)
                .padding(11)
                .background(PokerColors.deepBg)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                )
                .onChange(of: text.wrappedValue) { _, newValue in
                    onChange(newValue)
                    errorMessage = nil
                }
        }
    }

    private func submitCreate() {
        let generatedId = Int64.random(in: 100_000...999_999)
        let parsedId = Int64(clubIdInput.trimmingCharacters(in: .whitespacesAndNewlines)) ?? generatedId
        let effectiveId = parsedId > 0 ? parsedId : generatedId
        let cleanName = clubName.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawNick = session.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNick = String((rawNick.isEmpty ? "Owner" : rawNick).prefix(32))

        guard !cleanName.isEmpty else {
            errorMessage = "Club Name cannot be empty."
            return
        }

        Task {
            submitting = true
            errorMessage = nil
            let res = await api.createClub(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: effectiveId,
                name: cleanName,
                ownerNickname: cleanNick,
                allowMembersToHost: allowMembersToHost,
                showLedgerToAll: showLedgerToAll,
                showMembersToAll: showMembersToAll,
                autoApproveJoinRequests: autoApproveJoinRequests
            )
            submitting = false
            switch res {
            case let .success(created):
                onCreated(
                    ClubSummary(
                        clubId: created.clubId,
                        name: created.name,
                        ownerId: session.userId,
                        role: "Owner",
                        nickname: cleanNick,
                        status: "Active",
                        allowMembersToHost: allowMembersToHost,
                        showLedgerToAll: showLedgerToAll
                    )
                )
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Failed to create club")
            }
        }
    }
}

private struct JoinClubSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let initialCode: String?
    let onDismiss: () -> Void
    let onJoined: (ClubSummary) -> Void

    @State private var codeOrIdInput: String
    @State private var nickname: String
    @State private var submitting: Bool = false
    @State private var errorMessage: String?

    init(
        api: PokerApiClient,
        session: UserSession,
        initialCode: String?,
        onDismiss: @escaping () -> Void,
        onJoined: @escaping (ClubSummary) -> Void
    ) {
        self.api = api
        self.session = session
        self.initialCode = initialCode
        self.onDismiss = onDismiss
        self.onJoined = onJoined
        _codeOrIdInput = State(initialValue: initialCode ?? "")
        _nickname = State(initialValue: String(session.displayName.prefix(32)))
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Paste a club invite link or 8-character invite code. An admin or manager will review your request.")
                    .font(.system(size: 13))
                    .foregroundColor(PokerColors.textMuted)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Invite Link or Code")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PokerColors.textMuted)
                    TextField("e.g. ABCD2345 or invite link", text: $codeOrIdInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 14))
                        .foregroundColor(PokerColors.textPrimary)
                        .padding(11)
                        .background(PokerColors.deepBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                        )
                        .onChange(of: codeOrIdInput) { _, newValue in
                            if newValue.count > 128 { codeOrIdInput = String(newValue.prefix(128)) }
                            errorMessage = nil
                        }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Club Nickname (optional)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PokerColors.textMuted)
                    TextField("Club Nickname", text: $nickname)
                        .font(.system(size: 14))
                        .foregroundColor(PokerColors.textPrimary)
                        .padding(11)
                        .background(PokerColors.deepBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                        )
                        .onChange(of: nickname) { _, newValue in
                            if newValue.count > 32 { nickname = String(newValue.prefix(32)) }
                        }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.errorTint)
                }

                Spacer()

                Button {
                    submitJoin()
                } label: {
                    HStack {
                        if submitting { ProgressView().tint(.white) }
                        Text(submitting ? "Sending..." : "Request Join")
                            .font(.system(size: 15, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(PokerColors.emeraldAction)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(submitting)
            }
            .padding(20)
            .background(PokerColors.surfaceDark.ignoresSafeArea())
            .navigationTitle("Request to Join Club")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if !submitting { onDismiss() }
                    }
                    .foregroundColor(PokerColors.textMuted)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(submitting)
    }

    private func submitJoin() {
        let trimmed = codeOrIdInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let inviteCode = extractClubInviteCode(trimmed)
        let numericId = Int64(trimmed).flatMap { $0 > 0 ? $0 : nil }

        guard inviteCode != nil || numericId != nil else {
            errorMessage = "Enter a valid club invite link or 8-character invite code."
            return
        }

        let cleanNick = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let nickArg = cleanNick.isEmpty ? nil : cleanNick

        Task {
            submitting = true
            errorMessage = nil
            let res: Result<ClubSummary, Error>
            if let inviteCode {
                res = await api.joinClubByCode(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    code: inviteCode,
                    nickname: nickArg
                )
            } else {
                res = await api.joinClub(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    clubId: numericId!,
                    nickname: nickArg
                )
            }
            submitting = false
            switch res {
            case let .success(summary):
                onJoined(summary)
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Failed to request join")
            }
        }
    }
}

struct LaunchClubTableSheet: View {
    let api: PokerApiClient
    let session: UserSession
    let userPrefs: UserPreferencesStore
    let club: ClubSummary
    let clubSettings: ClubSettings
    let remoteConfig: RemoteConfig
    let existingTodayTableNames: [String]
    let initialSchedule: ClubGameSchedule?
    let onDismiss: () -> Void
    let onCreated: (_ tableId: Int64, _ tableName: String) -> Void

    private let blindPresets: [(Int64, Int64)] = [(5, 10), (10, 20), (25, 50), (50, 100)]

    @State private var customTableName: String
    @State private var hasEditedTableName: Bool = false
    @State private var variant: TableLaunchVariant
    @State private var maxSeats: Int
    @State private var smallBlind: Int64
    @State private var bigBlind: Int64
    @State private var customBlindsExpanded: Bool
    @State private var smallBlindText: String
    @State private var bigBlindText: String
    @State private var hasEditedBigBlind: Bool
    @State private var minBuyinInput: String
    @State private var maxBuyinInput: String
    @State private var actionClockMs: Int64?
    @State private var timebankInitialMs: Int64
    @State private var timebankMaxChips: Int
    @State private var disconnectGraceMs: Int64
    @State private var allowRit: Bool
    @State private var allowRabbit: Bool
    @State private var allowUtgStraddle: Bool
    @State private var allowMissStraddle: Bool
    @State private var requireBuyinApproval: Bool
    @State private var clubPoolEnabled: Bool
    @State private var clubPoolBps: Int
    @State private var clubPoolCapInput: String
    @State private var clubPoolNoFlop: Bool
    @State private var launching: Bool = false
    @State private var errorMessage: String?

    init(
        api: PokerApiClient,
        session: UserSession,
        userPrefs: UserPreferencesStore,
        club: ClubSummary,
        clubSettings: ClubSettings = ClubSettings(),
        remoteConfig: RemoteConfig = .default,
        existingTodayTableNames: [String] = [],
        initialSchedule: ClubGameSchedule? = nil,
        onDismiss: @escaping () -> Void,
        onCreated: @escaping (_ tableId: Int64, _ tableName: String) -> Void
    ) {
        self.api = api
        self.session = session
        self.userPrefs = userPrefs
        self.club = club
        self.clubSettings = clubSettings
        self.remoteConfig = remoteConfig
        self.existingTodayTableNames = existingTodayTableNames
        self.initialSchedule = initialSchedule
        self.onDismiss = onDismiss
        self.onCreated = onCreated

        let saved = userPrefs.loadTableCreationDefaults()
        let initialVariant = initialSchedule.map { TableLaunchVariant.fromWire($0.variant) } ?? saved.variant
        let initialSeats = initialSchedule.map { min(max($0.maxSeats, 2), 9) } ?? saved.maxSeats
        let initialSb = max(initialSchedule?.smallBlind ?? saved.smallBlind, 1)
        let initialBb = max(initialSchedule?.bigBlind ?? saved.bigBlind, initialSb)
        let prefillName = initialSchedule?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let initialName = prefillName.isEmpty
            ? disambiguateTableName(
                baseName: formatAutoTableName(variant: initialVariant.rawValue, smallBlind: initialSb, bigBlind: initialBb),
                existingNamesOnSameDay: existingTodayTableNames
            )
            : String(prefillName.prefix(48))
        let resolvedMinBuyin: Int64 = initialSchedule == nil
            ? saved.minBuyin
            : min(max(initialBb * 20, clubMinBuyinFloor), clubMaxBuyinCeiling)
        let resolvedMaxBuyin: Int64 = initialSchedule == nil
            ? saved.maxBuyin
            : min(max(initialBb * 100, resolvedMinBuyin), clubMaxBuyinCeiling)
        _customTableName = State(initialValue: initialName)
        _hasEditedTableName = State(initialValue: !prefillName.isEmpty)
        _variant = State(initialValue: initialVariant)
        _maxSeats = State(initialValue: initialSeats)
        _smallBlind = State(initialValue: initialSb)
        _bigBlind = State(initialValue: initialBb)
        let isPreset = [(Int64(5), Int64(10)), (10, 20), (25, 50), (50, 100)].contains { $0.0 == initialSb && $0.1 == initialBb }
        _customBlindsExpanded = State(initialValue: !isPreset)
        _smallBlindText = State(initialValue: String(initialSb))
        _bigBlindText = State(initialValue: String(initialBb))
        _hasEditedBigBlind = State(initialValue: initialBb != initialSb * 2)
        _minBuyinInput = State(initialValue: String(resolvedMinBuyin))
        _maxBuyinInput = State(initialValue: String(resolvedMaxBuyin))
        _actionClockMs = State(initialValue: saved.actionClockMs)
        _timebankInitialMs = State(initialValue: saved.timebankInitialMs)
        _timebankMaxChips = State(initialValue: saved.timebankMaxChips)
        _disconnectGraceMs = State(initialValue: saved.disconnectGraceMs)
        _allowRit = State(initialValue: saved.allowRunItTwice)
        _allowRabbit = State(initialValue: saved.allowRabbitHunt)
        _allowUtgStraddle = State(initialValue: saved.allowUtgStraddle)
        _allowMissStraddle = State(initialValue: saved.allowMississippiStraddle)
        _requireBuyinApproval = State(initialValue: saved.requireBuyinApproval)
        _clubPoolEnabled = State(initialValue: clubSettings.defaultClubPoolBps > 0)
        _clubPoolBps = State(initialValue: clubSettings.defaultClubPoolBps > 0 ? clubSettings.defaultClubPoolBps : 500)
        _clubPoolCapInput = State(
            initialValue: clubSettings.defaultClubPoolCapChips > 0
                ? String(clubSettings.defaultClubPoolCapChips)
                : String(saved.bigBlind * 3)
        )
        _clubPoolNoFlop = State(initialValue: clubSettings.defaultClubPoolNoFlopNoDrop)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(club.name) • \(club.role)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(PokerColors.gold)

                    let suggestedName = disambiguateTableName(
                        baseName: formatAutoTableName(variant: variant.rawValue, smallBlind: smallBlind, bigBlind: bigBlind),
                        existingNamesOnSameDay: existingTodayTableNames
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Table Name")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        HStack(spacing: 8) {
                            TextField(
                                suggestedName,
                                text: Binding(
                                    get: { customTableName },
                                    set: { next in
                                        hasEditedTableName = true
                                        customTableName = String(next.prefix(48))
                                        errorMessage = nil
                                    }
                                )
                            )
                            .font(.system(size: 14))
                            .foregroundColor(PokerColors.textPrimary)
                            if !customTableName.isEmpty {
                                Button {
                                    hasEditedTableName = true
                                    customTableName = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 15))
                                        .foregroundColor(PokerColors.textMuted)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Clear table name")
                            }
                        }
                        .padding(11)
                        .background(PokerColors.deepBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                        )
                    }

                    HStack(spacing: 8) {
                        ForEach(TableLaunchVariant.allCases, id: \.self) { v in
                            chipButton(title: v.label, selected: variant == v) {
                                variant = v
                                if !hasEditedTableName {
                                    customTableName = disambiguateTableName(
                                        baseName: formatAutoTableName(variant: v.rawValue, smallBlind: smallBlind, bigBlind: bigBlind),
                                        existingNamesOnSameDay: existingTodayTableNames
                                    )
                                }
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        Text("Seats:")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(PokerColors.textMuted)
                        ForEach([2, 6, 9], id: \.self) { seats in
                            chipButton(title: "\(seats)-Max", selected: maxSeats == seats) {
                                maxSeats = seats
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Text("Blinds:")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(PokerColors.textMuted)
                                ForEach(blindPresets, id: \.1) { sb, bb in
                                    chipButton(
                                        title: "\(sb)/\(bb)",
                                        selected: !customBlindsExpanded && smallBlind == sb && bigBlind == bb
                                    ) {
                                        customBlindsExpanded = false
                                        smallBlind = sb
                                        bigBlind = bb
                                        smallBlindText = String(sb)
                                        bigBlindText = String(bb)
                                        hasEditedBigBlind = false
                                        minBuyinInput = String(bb * 20)
                                        maxBuyinInput = String(bb * 100)
                                        errorMessage = nil
                                    }
                                }
                                let isCustomSelected = customBlindsExpanded || !blindPresets.contains { $0.0 == smallBlind && $0.1 == bigBlind }
                                chipButton(title: "Custom", selected: isCustomSelected) {
                                    customBlindsExpanded.toggle()
                                    if customBlindsExpanded {
                                        smallBlindText = String(smallBlind)
                                        bigBlindText = String(bigBlind)
                                        hasEditedBigBlind = bigBlind != smallBlind * 2
                                    }
                                }
                            }
                        }
                        if customBlindsExpanded {
                            HStack(spacing: 10) {
                                buyinField(title: "Small Blind", text: $smallBlindText)
                                    .onChange(of: smallBlindText) { _, newValue in
                                        let capped = String(newValue.prefix(6))
                                        if capped != newValue { smallBlindText = capped }
                                        if let sb = Int64(capped), sb > 0 {
                                            smallBlind = sb
                                            if !hasEditedBigBlind {
                                                let autoBb = sb * 2
                                                bigBlind = autoBb
                                                bigBlindText = String(autoBb)
                                            }
                                        }
                                    }
                                buyinField(title: "Big Blind", text: $bigBlindText)
                                    .onChange(of: bigBlindText) { _, newValue in
                                        let capped = String(newValue.prefix(6))
                                        if capped != newValue { bigBlindText = capped }
                                        hasEditedBigBlind = true
                                        if let bb = Int64(capped), bb > 0 {
                                            bigBlind = bb
                                        }
                                    }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Text("Buy-in:")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(PokerColors.textMuted)
                                ForEach([(Int64(20), Int64(100)), (40, 100), (50, 200)], id: \.0) { minMult, maxMult in
                                    let minVal = bigBlind * minMult
                                    let maxVal = bigBlind * maxMult
                                    chipButton(
                                        title: "\(minMult)–\(maxMult) BB",
                                        selected: Int64(minBuyinInput) == minVal && Int64(maxBuyinInput) == maxVal
                                    ) {
                                        minBuyinInput = String(minVal)
                                        maxBuyinInput = String(maxVal)
                                        errorMessage = nil
                                    }
                                }
                            }
                        }
                        HStack(spacing: 10) {
                            buyinField(title: "Min Buy-In (chips)", text: $minBuyinInput)
                            buyinField(title: "Max Buy-In (chips)", text: $maxBuyinInput)
                        }
                    }

                    Text("Guardrails: virtual chip buy-in range \(clubMinBuyinFloor) .. \(clubMaxBuyinCeiling)")
                        .font(.system(size: 11))
                        .foregroundColor(PokerColors.textMuted)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Text("Timer:")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                            ForEach([(Int64(15_000), "15s"), (20_000, "20s"), (30_000, "30s"), (nil as Int64?, "Off")], id: \.1) { ms, label in
                                chipButton(title: label, selected: actionClockMs == ms) {
                                    actionClockMs = ms
                                }
                            }
                        }
                    }

                    if actionClockMs != nil {
                        VStack(alignment: .leading, spacing: 4) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    Text("Timebank:")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(PokerColors.textMuted)
                                    ForEach([(Int64(0), "Off"), (Int64(15_000), "15s"), (Int64(30_000), "30s"), (Int64(60_000), "60s")], id: \.0) { ms, label in
                                        chipButton(title: label, selected: timebankInitialMs == ms) {
                                            timebankInitialMs = ms
                                        }
                                    }
                                }
                            }
                            if timebankInitialMs > 0 {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        Text("TB Chips:")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(PokerColors.textMuted)
                                        ForEach([1, 2, 3, 5], id: \.self) { count in
                                            chipButton(title: "\(count)x", selected: timebankMaxChips == count) {
                                                timebankMaxChips = count
                                            }
                                        }
                                    }
                                }
                            }
                            Text("Replenishes every 10 hands")
                                .font(.system(size: 11))
                                .foregroundColor(PokerColors.textMuted)
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Text("Grace:")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PokerColors.textMuted)
                            ForEach([(Int64(30_000), "30s"), (60_000, "60s"), (90_000, "90s")], id: \.0) { ms, label in
                                chipButton(title: label, selected: disconnectGraceMs == ms) {
                                    disconnectGraceMs = ms
                                }
                            }
                        }
                    }

                    VStack(spacing: 8) {
                        Toggle("Allow Run It Twice", isOn: $allowRit)
                        Toggle("Allow Rabbit Hunt", isOn: $allowRabbit)
                        Toggle("UTG Straddle (2×BB)", isOn: $allowUtgStraddle)
                        Toggle("Button Straddle (2×BB)", isOn: $allowMissStraddle)
                        Toggle("Buy-in & Reload Approval", isOn: $requireBuyinApproval)
                    }
                    .tint(PokerColors.gold)
                    .font(.system(size: 14))
                    .foregroundColor(PokerColors.textPrimary)

                    if remoteConfig.tables.clubPoolEnabled && club.isAdminOrManager {
                        VStack(alignment: .leading, spacing: 10) {
                            Divider().overlay(PokerColors.surfaceElevated)
                            Toggle("Club Pool (Play Chips)", isOn: $clubPoolEnabled)
                                .tint(PokerColors.gold)
                                .font(.system(size: 14))
                                .foregroundColor(PokerColors.textPrimary)
                            Text("Virtual play chips tracked in the club owner ledger. Leave off for zero-pool tables.")
                                .font(.system(size: 11))
                                .foregroundColor(PokerColors.textMuted)
                            if clubPoolEnabled {
                                let maxBps = min(max(remoteConfig.tables.clubPoolMaxBps, 0), 1000)
                                let pctOptions = [250, 500, 750, 1000].filter { $0 <= maxBps }
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        Text("Rate:")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(PokerColors.textMuted)
                                        ForEach(pctOptions, id: \.self) { bps in
                                            let label = bps % 100 == 0
                                                ? "\(bps / 100)%"
                                                : String(format: "%.1f%%", Double(bps) / 100.0)
                                            chipButton(title: label, selected: clubPoolBps == bps) {
                                                clubPoolBps = bps
                                            }
                                        }
                                    }
                                }
                                let effectiveBb: Int64 = {
                                    if customBlindsExpanded, let bb = Int64(bigBlindText), bb > 0 {
                                        return bb
                                    }
                                    return bigBlind
                                }()
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        Text("Cap:")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(PokerColors.textMuted)
                                        ForEach([1, 2, 3, 5], id: \.self) { mult in
                                            let capVal = effectiveBb * Int64(mult)
                                            chipButton(
                                                title: "\(mult) BB",
                                                selected: clubPoolCapInput == String(capVal)
                                            ) {
                                                clubPoolCapInput = String(capVal)
                                                errorMessage = nil
                                            }
                                        }
                                    }
                                }
                                buyinField(title: "Club Pool cap (chips)", text: $clubPoolCapInput)
                                    .onChange(of: clubPoolCapInput) { _, newValue in
                                        let digits = String(newValue.filter(\.isNumber).prefix(6))
                                        if digits != newValue { clubPoolCapInput = digits }
                                    }
                                Toggle("No Flop, No Drop", isOn: $clubPoolNoFlop)
                                    .tint(PokerColors.gold)
                                    .font(.system(size: 14))
                                    .foregroundColor(PokerColors.textPrimary)
                            }
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 12))
                            .foregroundColor(PokerColors.errorTint)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PokerColors.crimsonFold.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    Button {
                        launchClubTable()
                    } label: {
                        HStack {
                            if launching { ProgressView().tint(PokerColors.onGold) }
                            Text(launching ? "Launching..." : "Launch Club Table")
                                .font(.system(size: 15, weight: .bold))
                        }
                        .foregroundColor(PokerColors.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(PokerColors.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(launching)
                }
                .padding(20)
                .dismissKeyboardOnTap()
            }
            .scrollDismissesKeyboard(.immediately)
            .keyboardDoneToolbar()
            .background(PokerColors.surfaceDark.ignoresSafeArea())
            .navigationTitle("Launch Club Table")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if !launching { onDismiss() }
                    }
                    .foregroundColor(PokerColors.textMuted)
                }
            }
        }
        .interactiveDismissDisabled(launching)
    }

    private func chipButton(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            dismissKeyboard()
            action()
        } label: {
            Text(title)
                .font(.system(size: 12, weight: selected ? .bold : .medium))
                .foregroundColor(selected ? PokerColors.onGold : PokerColors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? PokerColors.gold : PokerColors.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func buyinField(title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(PokerColors.textMuted)
            TextField(title, text: text)
                .keyboardType(.numberPad)
                .font(.system(size: 14, design: .monospaced))
                .foregroundColor(PokerColors.textPrimary)
                .padding(11)
                .background(PokerColors.deepBg)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
                )
                .onChange(of: text.wrappedValue) { _, newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(7))
                    if digits != newValue { text.wrappedValue = digits }
                    errorMessage = nil
                }
        }
        .frame(maxWidth: .infinity)
    }

    private func launchClubTable() {
        dismissKeyboard()
        if customBlindsExpanded {
            smallBlind = Int64(smallBlindText) ?? 0
            bigBlind = Int64(bigBlindText) ?? 0
        }
        if smallBlind <= 0 || bigBlind < smallBlind {
            errorMessage = "Enter valid Play Chips blinds (Big Blind must be \u{2265} Small Blind)."
            return
        }
        let cleanCustom = customTableName.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = cleanCustom.isEmpty
            ? formatAutoTableName(variant: variant.rawValue, smallBlind: smallBlind, bigBlind: bigBlind)
            : cleanCustom
        let resolvedName = disambiguateTableName(
            baseName: baseName,
            existingNamesOnSameDay: existingTodayTableNames
        )
        guard let minBuyin = Int64(minBuyinInput), let maxBuyin = Int64(maxBuyinInput) else {
            errorMessage = "Enter valid numeric min and max buy-in chip amounts."
            return
        }
        if minBuyin < clubMinBuyinFloor {
            errorMessage = "Min buy-in must be at least \(clubMinBuyinFloor) virtual chips."
            return
        }
        if maxBuyin > clubMaxBuyinCeiling {
            errorMessage = "Max buy-in cannot exceed \(clubMaxBuyinCeiling) virtual chips."
            return
        }
        if minBuyin > maxBuyin {
            errorMessage = "Min buy-in cannot exceed max buy-in."
            return
        }
        let poolActive = remoteConfig.tables.clubPoolEnabled && club.isAdminOrManager && clubPoolEnabled
        if poolActive && (Int64(clubPoolCapInput) ?? 0) <= 0 {
            errorMessage = "Club Pool cap must be greater than 0 chips."
            return
        }
        let resolvedPoolBps = poolActive ? min(max(clubPoolBps, 0), remoteConfig.tables.clubPoolMaxBps) : 0
        let resolvedPoolCap: Int64 = poolActive ? (Int64(clubPoolCapInput) ?? 0) : 0

        Task {
            launching = true
            errorMessage = nil
            let effectiveTbMs = actionClockMs == nil ? 0 : timebankInitialMs
            let res = await api.createClubTable(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: club.clubId,
                tableName: resolvedName,
                variant: variant.rawValue,
                maxSeats: maxSeats,
                smallBlind: smallBlind,
                bigBlind: bigBlind,
                minBuyin: minBuyin,
                maxBuyin: maxBuyin,
                actionClockMs: actionClockMs,
                timebankInitialMs: effectiveTbMs,
                timebankMaxChips: effectiveTbMs > 0 ? timebankMaxChips : 0,
                timebankReplenishHands: 10,
                disconnectGraceMs: disconnectGraceMs,
                allowRunItTwice: allowRit,
                allowRabbitHunt: allowRabbit,
                allowUtgStraddle: allowUtgStraddle,
                allowMississippiStraddle: allowMissStraddle,
                requireBuyinApproval: requireBuyinApproval,
                proTier: false,
                clubPoolBps: resolvedPoolBps,
                clubPoolCapChips: resolvedPoolCap,
                clubPoolNoFlopNoDrop: clubPoolNoFlop
            )
            launching = false
            switch res {
            case let .success(created):
                userPrefs.saveTableCreationDefaults(
                    TableCreationDefaults(
                        variant: variant,
                        maxSeats: maxSeats,
                        smallBlind: smallBlind,
                        bigBlind: bigBlind,
                        minBuyin: minBuyin,
                        maxBuyin: maxBuyin,
                        actionClockMs: actionClockMs,
                        timebankInitialMs: timebankInitialMs,
                        timebankMaxChips: timebankMaxChips,
                        disconnectGraceMs: disconnectGraceMs,
                        allowRunItTwice: allowRit,
                        allowRabbitHunt: allowRabbit,
                        allowUtgStraddle: allowUtgStraddle,
                        allowMississippiStraddle: allowMissStraddle,
                        requireBuyinApproval: requireBuyinApproval
                    )
                )
                onCreated(created.tableId, resolvedName)
            case let .failure(err):
                errorMessage = err.userFriendlyMessage(fallback: "Unable to launch club table")
            }
        }
    }
}
