import ClubPokerCore
import SwiftUI
import UserNotifications

struct NotificationBellButtonView: View {
    let unreadCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "bell.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(PokerColors.gold)
                    .frame(width: 44, height: 44)

                if unreadCount > 0 {
                    let label = unreadCount > 9 ? "9+" : "\(unreadCount)"
                    Text(label)
                        .font(.system(size: 9, weight: .heavy).monospacedDigit())
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(PokerColors.crimsonFold, in: Capsule())
                        .overlay(Capsule().strokeBorder(PokerColors.goldBright, lineWidth: 1))
                        .offset(x: -5, y: 4)
                        .accessibilityIdentifier("lobby_notif_badge")
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Notifications")
        .accessibilityIdentifier("lobby_notif_bell")
    }
}

struct NotificationsSheetView: View {
    let api: PokerApiClient
    let session: UserSession
    let clubs: [ClubSummary]
    let onUnreadCountChanged: (Int) -> Void
    let onOpenNotification: (NotificationItem) -> Void
    let onDismiss: () -> Void

    private enum FeedFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case actionNeeded = "Action Needed"
        case unread = "Unread"
        var id: String { rawValue }
    }

    @ObservedObject private var pushCoordinator = PushNotificationCoordinator.shared
    @State private var showingPrefs = false
    @State private var loading = true
    @State private var notifications: [NotificationItem] = []
    @State private var actionRequiredCount: Int = 0
    @State private var selectedFilter: FeedFilter = .all
    @State private var busyActionIds: Set<Int64> = []
    @State private var didMarkFyiOnClose = false
    @State private var prefs = NotificationPreferences()
    @State private var errorMessage: String?

    private var filteredNotifications: [NotificationItem] {
        switch selectedFilter {
        case .all:
            return notifications
        case .actionNeeded:
            return notifications.filter(\.isActionablePending)
        case .unread:
            return notifications.filter { !$0.isRead }
        }
    }

    private var actionNeededItems: [NotificationItem] {
        filteredNotifications.filter(\.isActionablePending)
    }

    private var recentUpdateItems: [NotificationItem] {
        filteredNotifications.filter { !$0.isActionablePending }
    }

    var body: some View {
        VStack(spacing: 10) {
            SheetHeaderBar(
                title: showingPrefs ? "Notification Settings" : "Notifications",
                onDismiss: {
                    markFyiReadOnceOnClose()
                    onDismiss()
                }
            ) {
                HStack(spacing: 10) {
                    if !showingPrefs && notifications.contains(where: { !$0.isRead && !$0.isActionablePending }) {
                        Button("Mark all read") {
                            markAllRead()
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        .accessibilityIdentifier("notif_mark_all_read_btn")
                    }
                    Button {
                        showingPrefs.toggle()
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .foregroundColor(showingPrefs ? PokerColors.gold : PokerColors.textMuted)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(showingPrefs ? "Back to feed" : "Notification settings")
                }
            }
            .padding(.bottom, 2)

            PokerHairlineDivider()

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.errorTint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(PokerColors.crimsonFold.opacity(0.2), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(PokerColors.crimsonFold.opacity(0.45), lineWidth: 1)
                    )
            }

            if showingPrefs {
                preferencesList
            } else {
                filterChipsBar
                feedBodyView
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PokerColors.sheetBg.ignoresSafeArea())
        .task(id: "\(session.userId)|\(session.serverUrl)") {
            await loadAll()
        }
        .onDisappear {
            markFyiReadOnceOnClose()
        }
        .presentationDetents([.medium, .large])
        .pokerSheetChrome()
    }

    @ViewBuilder
    private var filterChipsBar: some View {
        let pendingCount = max(actionRequiredCount, notifications.filter(\.isActionablePending).count)
        HStack(spacing: 8) {
            ForEach(FeedFilter.allCases) { filter in
                let isSelected = selectedFilter == filter
                let label: String = {
                    if filter == .actionNeeded && pendingCount > 0 {
                        return "Action Needed (\(pendingCount))"
                    }
                    return filter.rawValue
                }()
                Button {
                    selectedFilter = filter
                } label: {
                    Text(label)
                        .font(PokerTypography.labelMedium.weight(.bold).monospacedDigit())
                        .foregroundColor(isSelected ? PokerColors.onGold : PokerColors.textPrimary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .background(
                            isSelected ? PokerColors.gold : PokerColors.surfaceElevated,
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isSelected ? PokerColors.goldBright.opacity(0.7) : PokerColors.borderSubtle,
                                    lineWidth: 1
                                )
                        )
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(
                    filter == .all ? "notif_chip_all" : (filter == .actionNeeded ? "notif_chip_action" : "notif_chip_unread")
                )
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var feedBodyView: some View {
        if loading && notifications.isEmpty {
            Spacer()
            PokerStateCardView(
                kind: .loading,
                title: "Loading Notifications",
                message: "Checking for recent updates and requests…"
            )
            Spacer()
        } else if let errorMessage, notifications.isEmpty {
            Spacer()
            PokerStateCardView(
                kind: .error,
                title: "Couldn't Load Notifications",
                message: errorMessage,
                retryTitle: "Retry",
                onRetry: { Task { await loadAll() } }
            )
            Spacer()
        } else if filteredNotifications.isEmpty {
            Spacer()
            PokerSurfaceCard(accentBorder: false, cornerRadius: 16, padding: 20) {
                VStack(spacing: 12) {
                    Image(systemName: "bell.slash")
                        .font(.title2.weight(.semibold))
                        .foregroundColor(PokerColors.gold)
                        .frame(width: 48, height: 48)
                        .background(PokerColors.gold.opacity(0.12), in: Circle())
                        .overlay(Circle().strokeBorder(PokerColors.borderGold.opacity(0.55), lineWidth: 1))
                        .accessibilityHidden(true)
                    Text(selectedFilter == .all ? "No Notifications Yet" : "No Matching Notifications")
                        .font(PokerTypography.titleMedium)
                        .foregroundColor(PokerColors.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(selectedFilter == .all
                        ? "Club invites, game alerts, and requests will appear here."
                        : "Try switching filters to see all notifications.")
                        .font(PokerTypography.bodyMedium)
                        .foregroundColor(PokerColors.textMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(PokerScreenStateKind.empty.accessibilityId)
            Spacer()
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if !actionNeededItems.isEmpty {
                        sectionLabel("ACTION NEEDED", tint: PokerColors.signalFair)
                        ForEach(actionNeededItems) { item in
                            notificationRow(item, highlightedAction: true)
                        }
                    }
                    if !recentUpdateItems.isEmpty {
                        sectionLabel("RECENT UPDATES", tint: PokerColors.textMuted)
                            .padding(.top, actionNeededItems.isEmpty ? 0 : 6)
                        ForEach(recentUpdateItems) { item in
                            notificationRow(item, highlightedAction: false)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func sectionLabel(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(PokerTypography.labelSmall.weight(.heavy))
            .tracking(0.8)
            .foregroundColor(tint)
            .padding(.horizontal, 2)
    }

    private var preferencesList: some View {
        ScrollView {
            VStack(spacing: 10) {
                iosPushStatusCard

                prefToggleRow(
                    title: "New Club Games",
                    subtitle: "Alert when a club table starts",
                    isOn: Binding(
                        get: { prefs.clubTableStarted },
                        set: { updatePrefs { $0.clubTableStarted = $1 } ($0) }
                    )
                )
                prefToggleRow(
                    title: "Club Join Requests",
                    subtitle: "Alert Owners & Managers when players ask to join",
                    isOn: Binding(
                        get: { prefs.clubJoinRequests },
                        set: { updatePrefs { $0.clubJoinRequests = $1 } ($0) }
                    )
                )
                prefToggleRow(
                    title: "Membership & Role Updates",
                    subtitle: "Approvals, Manager promotions, or removals",
                    isOn: Binding(
                        get: { prefs.membershipUpdates },
                        set: { updatePrefs { $0.membershipUpdates = $1 } ($0) }
                    )
                )
                prefToggleRow(
                    title: "Ledger Summaries",
                    subtitle: "Alert when a club ledger cycle closes",
                    isOn: Binding(
                        get: { prefs.ledgerUpdates },
                        set: { updatePrefs { $0.ledgerUpdates = $1 } ($0) }
                    )
                )
                prefToggleRow(
                    title: "Table & Credit Alerts",
                    subtitle: "Table removals and low hosting credits",
                    isOn: Binding(
                        get: { prefs.tableAlerts },
                        set: { updatePrefs { $0.tableAlerts = $1 } ($0) }
                    )
                )

                if !clubs.isEmpty {
                    PokerHairlineDivider()
                    Text("Mute Specific Clubs")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)

                    ForEach(clubs, id: \.clubId) { club in
                        let muted = prefs.mutedClubIds.contains(club.clubId)
                        prefToggleRow(
                            title: "Mute \(club.name)",
                            subtitle: "Silence game & join alerts for this club",
                            isOn: Binding(
                                get: { muted },
                                set: { nextMute in
                                    updatePrefs { p, val in
                                        if val {
                                            if !p.mutedClubIds.contains(club.clubId) {
                                                p.mutedClubIds.append(club.clubId)
                                            }
                                        } else {
                                            p.mutedClubIds.removeAll { $0 == club.clubId }
                                        }
                                    }(nextMute)
                                }
                            )
                        )
                    }
                }
            }
            .padding(.bottom, 16)
        }
    }

    private var iosPushStatusCard: some View {
        let statusInfo: (text: String, color: Color) = {
            if let regErr = pushCoordinator.lastRegistrationError, !regErr.isEmpty {
                return ("APNs Error: \(regErr)", PokerColors.errorTint)
            }
            if let syncErr = pushCoordinator.lastSyncError, !syncErr.isEmpty {
                return ("Sync Error: \(syncErr)", PokerColors.errorTint)
            }
            switch pushCoordinator.authorizationStatus {
            case .denied:
                return ("Notifications Disabled in iOS Settings", PokerColors.errorTint)
            case .authorized, .provisional, .ephemeral:
                if pushCoordinator.lastSyncedAt != nil {
                    return ("Push Active", PokerColors.emeraldAction)
                }
                return ("Registering device token for APNs...", PokerColors.gold)
            case .notDetermined:
                return ("Permission not yet requested", PokerColors.gold)
            @unknown default:
                return ("Checking push status...", PokerColors.textMuted)
            }
        }()

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("iOS Push Status")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                Text(statusInfo.text)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(statusInfo.color)
            }
            Spacer(minLength: 8)
            if pushCoordinator.authorizationStatus == .denied {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(PokerColors.goldBright)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(PokerColors.gold.opacity(0.14), in: Capsule())
                .overlay(Capsule().strokeBorder(PokerColors.borderGold, lineWidth: 1))
            } else {
                Button("Sync Push") {
                    pushCoordinator.requestPermissionAndSync(
                        api: api,
                        session: session,
                        forceResync: true
                    )
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(PokerColors.goldBright)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(PokerColors.gold.opacity(0.14), in: Capsule())
                .overlay(Capsule().strokeBorder(PokerColors.borderGold, lineWidth: 1))
            }
        }
        .padding(12)
        .background(
            LinearGradient(
                colors: [PokerColors.cardGradientTop, PokerColors.cardGradientBottom],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
        )
    }

    private func canInlineDecide(_ item: NotificationItem) -> Bool {
        guard item.isActionablePending else { return false }
        guard let applicant = item.applicantUserId, applicant > 0 else { return false }
        if item.kind == "CLUB_JOIN_REQUEST", let cid = item.clubId, cid > 0 {
            return true
        }
        if item.kind == "TOURNAMENT_ENTRY_REQUEST",
           let cid = item.clubId, cid > 0,
           let tid = item.tournamentId, tid > 0
        {
            return true
        }
        return false
    }

    @ViewBuilder
    private func notificationRow(_ item: NotificationItem, highlightedAction: Bool) -> some View {
        let isBusy = busyActionIds.contains(item.notificationId)
        let borderColor: Color = {
            if highlightedAction { return PokerColors.signalFair.opacity(0.75) }
            if !item.isRead { return PokerColors.borderGold }
            return PokerColors.borderSubtle
        }()
        let bgColor: Color = {
            if highlightedAction { return Color(hex: 0x261E0F).opacity(0.88) }
            if !item.isRead { return Color(hex: 0x153429) }
            return PokerColors.cardGradientBottom
        }()

        VStack(alignment: .leading, spacing: 8) {
            Button {
                if !item.isRead {
                    markSingleItemRead(item.notificationId)
                }
                onOpenNotification(item)
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: iconName(for: item.kind))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(highlightedAction ? PokerColors.signalFair : PokerColors.gold)
                        .frame(width: 24, height: 24)
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(item.title)
                                .font(PokerTypography.bodyMedium.weight(.bold))
                                .foregroundColor(PokerColors.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(formatRelativeSecs(item.createdAtSecs))
                                .font(PokerTypography.labelSmall.monospacedDigit())
                                .foregroundColor(PokerColors.textMuted)
                            if !item.isRead {
                                Circle()
                                    .fill(highlightedAction ? PokerColors.signalFair : PokerColors.goldBright)
                                    .frame(width: 8, height: 8)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(
                                                (highlightedAction ? PokerColors.signalFair : PokerColors.gold).opacity(0.35),
                                                lineWidth: 2
                                            )
                                            .padding(-2)
                                    )
                            }
                        }
                        Text(item.body)
                            .font(PokerTypography.labelMedium)
                            .foregroundColor(PokerColors.textMuted)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        if let resLabel = item.resolutionLabel, !resLabel.isEmpty {
                            PokerStatusPill(text: resLabel, tone: .neutral)
                                .padding(.top, 2)
                        }
                    }
                }
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if canInlineDecide(item) {
                HStack(spacing: 8) {
                    Button {
                        Task { await handleInlineDecision(item, approve: true) }
                    } label: {
                        HStack(spacing: 4) {
                            if isBusy {
                                ProgressView().scaleEffect(0.7).tint(PokerColors.onGold)
                            }
                            Text("Approve")
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundColor(PokerColors.onGold)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(PokerColors.gold, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)

                    Button {
                        Task { await handleInlineDecision(item, approve: false) }
                    } label: {
                        Text("Reject")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(PokerColors.errorTint)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .background(PokerColors.crimsonFold.opacity(0.24), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(PokerColors.crimsonFold.opacity(0.55), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                }
                .padding(.leading, 34)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(bgColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(borderColor, lineWidth: highlightedAction ? 1.25 : 1)
        )
    }

    private func prefToggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PokerColors.textPrimary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(PokerColors.textMuted)
            }
        }
        .tint(PokerColors.gold)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            LinearGradient(
                colors: [PokerColors.cardGradientTop, PokerColors.cardGradientBottom],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PokerColors.borderSubtle, lineWidth: 1)
        )
    }

    private func updatePrefs(_ mutate: @escaping (inout NotificationPreferences, Bool) -> Void) -> (Bool) -> Void {
        return { newVal in
            mutate(&prefs, newVal)
            let updated = prefs
            Task {
                if case let .success(saved) = await api.updateNotificationPreferences(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    prefs: updated
                ) {
                    prefs = saved
                }
            }
        }
    }

    private func markSingleItemRead(_ notificationId: Int64) {
        if let idx = notifications.firstIndex(where: { $0.notificationId == notificationId }) {
            notifications[idx].isRead = true
        }
        Task {
            let res = await api.markNotificationsRead(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                notificationIds: [notificationId]
            )
            if case let .success(unread) = res {
                onUnreadCountChanged(unread)
            }
        }
    }

    private func handleInlineDecision(_ item: NotificationItem, approve: Bool) async {
        guard let applicantUid = item.applicantUserId, applicantUid > 0, let cid = item.clubId, cid > 0 else { return }
        busyActionIds.insert(item.notificationId)
        errorMessage = nil
        defer { busyActionIds.remove(item.notificationId) }

        let result: Result<Void, Error>
        if item.kind == "CLUB_JOIN_REQUEST" {
            if approve {
                result = await api.approveClubRequest(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    clubId: cid,
                    targetUserId: applicantUid
                )
            } else {
                result = await api.rejectClubRequest(
                    serverUrl: session.serverUrl,
                    token: session.accessToken,
                    clubId: cid,
                    targetUserId: applicantUid
                )
            }
        } else if item.kind == "TOURNAMENT_ENTRY_REQUEST", let tid = item.tournamentId, tid > 0 {
            let action: TournamentDirectorAction = approve ? .approveEntry : .rejectEntry
            let dirRes = await api.performTournamentDirectorAction(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: cid,
                tournamentId: tid,
                action: action,
                targetUserId: applicantUid
            )
            result = dirRes.map { _ in () }
        } else {
            return
        }

        switch result {
        case .success:
            let nowSecs = Int64(Date().timeIntervalSince1970)
            if let idx = notifications.firstIndex(where: { $0.notificationId == item.notificationId }) {
                notifications[idx].isRead = true
                notifications[idx].resolvedAtSecs = nowSecs
                notifications[idx].resolutionLabel = approve ? "Approved" : "Rejected"
            }
            actionRequiredCount = max(0, actionRequiredCount - 1)
            let markRes = await api.markNotificationsRead(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                notificationIds: [item.notificationId]
            )
            if case let .success(unread) = markRes {
                onUnreadCountChanged(unread)
            } else {
                await loadAll()
            }
        case let .failure(err):
            if case let PokerApiError.http(statusCode, _) = err, statusCode == 409 {
                await loadAll()
                errorMessage = "This request was already handled."
            } else if !isBenignCancellationError(err) {
                errorMessage = err.userFriendlyMessage(fallback: approve ? "Could not approve request." : "Could not reject request.")
            }
        }
    }

    private func markFyiReadOnceOnClose() {
        guard !didMarkFyiOnClose else { return }
        didMarkFyiOnClose = true
        let hasUnreadFyi = notifications.contains { !$0.isRead && !$0.isActionablePending }
        guard hasUnreadFyi else { return }
        let apiRef = api
        let serverUrl = session.serverUrl
        let token = session.accessToken
        let onUnread = onUnreadCountChanged
        Task {
            if case let .success(counts) = await apiRef.markFyiNotificationsRead(
                serverUrl: serverUrl,
                token: token
            ) {
                onUnread(counts.unreadCount)
            }
        }
    }

    private func markAllRead() {
        Task {
            if case let .success(counts) = await api.markFyiNotificationsRead(
                serverUrl: session.serverUrl,
                token: session.accessToken
            ) {
                for i in notifications.indices {
                    if !notifications[i].isActionablePending {
                        notifications[i].isRead = true
                    }
                }
                if let serverActionRequired = counts.actionRequiredCount {
                    actionRequiredCount = serverActionRequired
                } else {
                    actionRequiredCount = notifications.filter(\.isActionablePending).count
                }
                onUnreadCountChanged(counts.unreadCount)
            }
        }
    }

    private func loadAll() async {
        loading = true
        errorMessage = nil
        async let feedTask = api.listNotifications(serverUrl: session.serverUrl, token: session.accessToken)
        async let prefsTask = api.getNotificationPreferences(serverUrl: session.serverUrl, token: session.accessToken)
        let (feedRes, prefsRes) = await (feedTask, prefsTask)
        switch feedRes {
        case let .success(res):
            notifications = res.notifications
            actionRequiredCount = res.actionRequiredCount
            onUnreadCountChanged(res.unreadCount)
        case let .failure(err):
            if !isBenignCancellationError(err) {
                errorMessage = err.userFriendlyMessage(fallback: "Failed to load notifications")
            }
        }
        if case let .success(loadedPrefs) = prefsRes {
            prefs = loadedPrefs
        }
        loading = false
    }

    private func iconName(for kind: String) -> String {
        switch kind {
        case "CLUB_TABLE_STARTED": return "suit.spade.fill"
        case "TABLE_RESUMED", "TABLE_RECOVERED", "TOURNAMENT_RESUMED": return "play.circle.fill"
        case "TABLE_BUYIN_REQUEST", "TABLE_BUYIN_DECISION": return "dollarsign.circle.fill"
        case "CLUB_JOIN_REQUEST", "CLUB_JOIN_DECISION": return "person.badge.plus"
        case "CLUB_ROLE_CHANGED": return "person.crop.circle.badge.checkmark"
        case "CLUB_LEDGER_CLOSED": return "list.bullet.rectangle"
        case "TOURNAMENT_CREATED", "TOURNAMENT_STARTED", "TOURNAMENT_FINAL_TABLE", "TOURNAMENT_FINISHED": return "trophy.fill"
        case "TOURNAMENT_STARTING_SOON": return "clock.badge.exclamationmark"
        case "TOURNAMENT_TABLE_MOVED": return "arrow.left.arrow.right.circle.fill"
        case "TOURNAMENT_ENTRY_REQUEST": return "person.badge.clock"
        case "TOURNAMENT_ENTRY_APPROVED": return "checkmark.seal.fill"
        case "TOURNAMENT_ENTRY_REJECTED", "TOURNAMENT_ENTRY_REMOVED", "TOURNAMENT_CANCELLED": return "xmark.octagon.fill"
        case "TOURNAMENT_ANNOUNCEMENT": return "megaphone.fill"
        case "LOW_HOSTING_CREDITS", "CLUB_MEMBER_REMOVED", "TABLE_PLAYER_KICKED": return "exclamationmark.triangle.fill"
        default: return "bell.fill"
        }
    }

    private func formatRelativeSecs(_ createdAtSecs: Int64) -> String {
        guard createdAtSecs > 0 else { return "" }
        let now = Int64(Date().timeIntervalSince1970)
        let diff = max(0, now - createdAtSecs)
        if diff < 60 { return "now" }
        if diff < 3600 { return "\(diff / 60)m" }
        if diff < 86_400 { return "\(diff / 3600)h" }
        return "\(diff / 86_400)d"
    }
}
