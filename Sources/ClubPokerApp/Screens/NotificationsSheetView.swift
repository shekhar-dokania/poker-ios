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
                    .frame(width: 32, height: 32)

                if unreadCount > 0 {
                    let label = unreadCount > 9 ? "9+" : "\(unreadCount)"
                    Text(label)
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(PokerColors.crimsonFold, in: Capsule())
                        .overlay(Capsule().strokeBorder(PokerColors.gold, lineWidth: 1))
                        .offset(x: 3, y: -2)
                }
            }
        }
        .accessibilityLabel("Notifications")
    }
}

struct NotificationsSheetView: View {
    let api: PokerApiClient
    let session: UserSession
    let clubs: [ClubSummary]
    let onUnreadCountChanged: (Int) -> Void
    let onOpenNotification: (NotificationItem) -> Void
    let onDismiss: () -> Void

    @ObservedObject private var pushCoordinator = PushNotificationCoordinator.shared
    @State private var showingPrefs = false
    @State private var loading = true
    @State private var notifications: [NotificationItem] = []
    @State private var prefs = NotificationPreferences()
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.errorTint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(PokerColors.crimsonFold.opacity(0.2), in: RoundedRectangle(cornerRadius: 10))
                }

                if showingPrefs {
                    preferencesList
                } else if loading && notifications.isEmpty {
                    Spacer()
                    ProgressView().tint(PokerColors.gold)
                    Spacer()
                } else if notifications.isEmpty {
                    Spacer()
                    Text("No notifications yet.")
                        .font(.system(size: 14))
                        .foregroundColor(PokerColors.textMuted)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(notifications) { item in
                                notificationRow(item)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .background(PokerColors.surfaceDark.ignoresSafeArea())
            .navigationTitle(showingPrefs ? "Notification Settings" : "Notifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onDismiss)
                        .foregroundColor(PokerColors.textMuted)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !showingPrefs && notifications.contains(where: { !$0.isRead }) {
                        Button("Mark all read") {
                            markAllRead()
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PokerColors.gold)
                    }
                    Button {
                        showingPrefs.toggle()
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .foregroundColor(showingPrefs ? PokerColors.gold : PokerColors.textMuted)
                    }
                    .accessibilityLabel(showingPrefs ? "Back to feed" : "Notification settings")
                }
            }
            .task(id: "\(session.userId)|\(session.serverUrl)") {
                await loadAll()
            }
        }
        .presentationDetents([.medium, .large])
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
                    title: "Ledger Settlements",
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
                    Divider().overlay(PokerColors.surfaceElevated)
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
                .foregroundColor(PokerColors.gold)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PokerColors.gold.opacity(0.15), in: Capsule())
            } else {
                Button("Sync Push") {
                    pushCoordinator.requestPermissionAndSync(
                        api: api,
                        session: session,
                        forceResync: true
                    )
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(PokerColors.gold)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PokerColors.gold.opacity(0.15), in: Capsule())
            }
        }
        .padding(12)
        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
    }

    private func notificationRow(_ item: NotificationItem) -> some View {
        Button {
            if !item.isRead {
                Task {
                    let res = await api.markNotificationsRead(
                        serverUrl: session.serverUrl,
                        token: session.accessToken,
                        notificationIds: [item.notificationId]
                    )
                    if case let .success(unread) = res {
                        onUnreadCountChanged(unread)
                    }
                }
            }
            onOpenNotification(item)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: iconName(for: item.kind))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(PokerColors.gold)
                    .frame(width: 24, height: 24)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(PokerColors.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        Text(formatRelativeSecs(item.createdAtSecs))
                            .font(.system(size: 11))
                            .foregroundColor(PokerColors.textMuted)
                        if !item.isRead {
                            Circle()
                                .fill(PokerColors.gold)
                                .frame(width: 8, height: 8)
                        }
                    }
                    Text(item.body)
                        .font(.system(size: 12))
                        .foregroundColor(PokerColors.textMuted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                item.isRead ? PokerColors.surfaceElevated.opacity(0.72) : Color(hex: 0x153429),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        item.isRead ? Color.clear : PokerColors.gold.opacity(0.55),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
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
        .background(PokerColors.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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

    private func markAllRead() {
        Task {
            if case let .success(unread) = await api.markNotificationsRead(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                all: true
            ) {
                for i in notifications.indices {
                    notifications[i].isRead = true
                }
                onUnreadCountChanged(unread)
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
            onUnreadCountChanged(res.unreadCount)
        case let .failure(err):
            errorMessage = err.localizedDescription
        }
        if case let .success(loadedPrefs) = prefsRes {
            prefs = loadedPrefs
        }
        loading = false
    }

    private func iconName(for kind: String) -> String {
        switch kind {
        case "CLUB_TABLE_STARTED": return "suit.spade.fill"
        case "TABLE_RESUMED", "TABLE_RECOVERED": return "play.circle.fill"
        case "TABLE_BUYIN_REQUEST", "TABLE_BUYIN_DECISION": return "dollarsign.circle.fill"
        case "CLUB_JOIN_REQUEST", "CLUB_JOIN_DECISION": return "person.badge.plus"
        case "CLUB_ROLE_CHANGED": return "person.crop.circle.badge.checkmark"
        case "CLUB_LEDGER_CLOSED": return "list.bullet.rectangle"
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
