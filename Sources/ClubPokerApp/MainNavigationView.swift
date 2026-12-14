import ClubPokerCore
import Combine
import SwiftUI

enum AppRoute: Hashable, Sendable {
    case clubs
    case clubDetail(clubId: Int64, clubName: String, role: String, status: String, nickname: String, initialOpenMembers: Bool)
    case clubLedger(clubId: Int64, clubName: String)
    case table(tableIdOrCode: String, roomCode: String?, tableName: String?, numericTableId: Int64?, instanceId: String)
    case tableHands(tableIdOrCode: String, tableName: String)
    case tableLedger(tableIdOrCode: String, tableName: String)
    case handReplay(handId: Int64?, shareSlug: String?)
    case billingRunway
    case grievance(initialCategory: String)
}

@MainActor
final class AppCoordinator: ObservableObject {
    let api: PokerApiClient
    let sessionStore: SessionStore
    let sessionCoordinator: AuthSessionCoordinator
    let userPrefs: UserPreferencesStore
    let storeBilling: StoreKitBillingService

    @Published var session: UserSession
    @Published var recentCodes: [String]
    @Published var recentTables: [RecentTableEntry]
    @Published var path: [AppRoute] = []
    @Published var pendingInviteCode: String?
    @Published var pendingTableCode: String?
    @Published var pendingHandShareSlug: String?
    @Published var unreadNotificationsCount: Int = 0
    @Published var showNotificationsSheet: Bool = false
    @Published var notifClubs: [ClubSummary] = []

    private var tableViewModels: [String: TableViewModel] = [:]
    private var unavailableTableInstanceIds: Set<String> = []
    private var lastPersistedTableInstanceId: String?
    private var autoResumedTableInstanceId: String?

    init(
        api: PokerApiClient = PokerApiClient(),
        sessionStore: SessionStore = SessionStore(),
        userPrefs: UserPreferencesStore = UserPreferencesStore(),
        storeBilling: StoreKitBillingService? = nil
    ) {
        self.api = api
        self.sessionStore = sessionStore
        self.sessionCoordinator = AuthSessionCoordinator(api: api, sessionStore: sessionStore)
        self.userPrefs = userPrefs
        self.storeBilling = storeBilling ?? StoreKitBillingService(api: api)
        let loaded = sessionStore.load()
        self.session = loaded
        self.recentCodes = sessionStore.recentRoomCodes(serverUrl: loaded.serverUrl)
        self.recentTables = sessionStore.recentTableIds(serverUrl: loaded.serverUrl)
        if loaded.isSignedIn && loaded.ageVerified,
           let resumable = sessionStore.loadActiveTable(serverUrl: loaded.serverUrl)
        {
            let resumedInstanceId = UUID().uuidString
            self.path = [
                .table(
                    tableIdOrCode: resumable.tableIdOrCode,
                    roomCode: resumable.roomCode,
                    tableName: resumable.tableName,
                    numericTableId: resumable.numericTableId,
                    instanceId: resumedInstanceId
                ),
            ]
            self.lastPersistedTableInstanceId = resumedInstanceId
            self.autoResumedTableInstanceId = resumedInstanceId
        }

        self.api.attachSessionCoordinator(self.sessionCoordinator)
        weak let weakSelf = self
        self.sessionCoordinator.setCallbacks(
            onSessionUpdated: { updated in
                await MainActor.run {
                    guard let strongSelf = weakSelf else { return }
                    let currentStored = strongSelf.sessionStore.load()
                    guard currentStored.isSignedIn,
                          ServerEnvironment.normalizeKey(currentStored.serverUrl) == ServerEnvironment.normalizeKey(updated.serverUrl),
                          currentStored.accessToken == updated.accessToken
                    else { return }
                    strongSelf.session = updated
                    PushNotificationCoordinator.shared.requestPermissionAndSync(
                        api: strongSelf.api,
                        session: updated
                    )
                }
            },
            onSessionInvalidated: {
                await MainActor.run {
                    guard let strongSelf = weakSelf else { return }
                    guard !strongSelf.sessionStore.load().isSignedIn else { return }
                    strongSelf.handleSessionInvalidated()
                }
            }
        )

        self.storeBilling.observeTransactionUpdates { [weak self] in
            guard let self, self.isAuthenticated else { return nil }
            return self.session
        }
        if isAuthenticated {
            startBillingRecoveryIfAuthenticated()
            PushNotificationCoordinator.shared.requestPermissionAndSync(api: api, session: session)
            refreshNotificationsBadge()
        }
        PushNotificationCoordinator.shared.onNotificationTap = { [weak self] target in
            Task { @MainActor in
                self?.handleNotificationDeepLink(target)
            }
        }
    }

    func startBillingRecoveryIfAuthenticated() {
        guard isAuthenticated else { return }
        let currentSession = session
        Task { [weak self] in
            guard let self, self.isAuthenticated else { return }
            await self.storeBilling.loadProducts()
            await self.storeBilling.recoverUnfinishedTransactions(session: currentSession)
        }
    }

    var isAuthenticated: Bool {
        session.isSignedIn && session.ageVerified
    }

    func handleIncomingURL(_ url: URL) {
        if url.scheme?.lowercased() == "clubpoker", url.host?.lowercased() == "auth" {
            return
        }
        if let slug = extractSharedHandSlug(url.absoluteString), !slug.isEmpty {
            if isAuthenticated {
                pendingHandShareSlug = nil
                dismissAutoResumedTableIfSoleRoute()
                push(.handReplay(handId: nil, shareSlug: slug))
            } else {
                pendingHandShareSlug = slug
            }
            return
        }
        if let tableCode = extractTableRoomCode(url.absoluteString), !tableCode.isEmpty {
            if isAuthenticated {
                pendingTableCode = nil
                if case let .table(existingIdOrCode, existingRoomCode, _, existingNumericId, _) = path.last,
                   existingIdOrCode.caseInsensitiveCompare(tableCode) == .orderedSame ||
                   existingRoomCode?.caseInsensitiveCompare(tableCode) == .orderedSame ||
                   (Int64(tableCode) != nil && existingNumericId == Int64(tableCode))
                {
                    autoResumedTableInstanceId = nil
                    return
                }
                dismissAutoResumedTableIfSoleRoute()
                openTable(
                    idOrCode: tableCode,
                    roomCode: tableCode,
                    tableName: nil,
                    numericTableId: Int64(tableCode)
                )
            } else {
                pendingTableCode = tableCode
            }
            return
        }
        guard let code = extractClubInviteCode(url.absoluteString), !code.isEmpty else { return }
        pendingInviteCode = code
        if isAuthenticated && path.last != .clubs {
            dismissAutoResumedTableIfSoleRoute()
            path.append(.clubs)
        }
    }

    func consumeInviteCode() {
        pendingInviteCode = nil
    }

    func updateServerUrl(_ normalized: String) {
        sessionStore.saveServerUrl(normalized)
        session.serverUrl = normalized
        recentCodes = sessionStore.recentRoomCodes(serverUrl: normalized)
        recentTables = sessionStore.recentTableIds(serverUrl: normalized)
    }

    func completeAuthentication(_ authed: UserSession) {
        sessionStore.save(authed)
        session = authed
        recentCodes = sessionStore.recentRoomCodes(serverUrl: authed.serverUrl)
        recentTables = sessionStore.recentTableIds(serverUrl: authed.serverUrl)
        path.removeAll()
        if let pendingSlug = pendingHandShareSlug, !pendingSlug.isEmpty {
            pendingHandShareSlug = nil
            push(.handReplay(handId: nil, shareSlug: pendingSlug))
        } else if let pendingTable = pendingTableCode, !pendingTable.isEmpty {
            pendingTableCode = nil
            openTable(
                idOrCode: pendingTable,
                roomCode: pendingTable,
                tableName: nil,
                numericTableId: Int64(pendingTable)
            )
        } else if let pending = pendingInviteCode, !pending.isEmpty {
            path.append(.clubs)
        }
        startBillingRecoveryIfAuthenticated()
        PushNotificationCoordinator.shared.requestPermissionAndSync(api: api, session: authed)
        refreshNotificationsBadge()
    }

    func updateAvatarId(_ avatarId: String?) {
        sessionStore.saveAvatarId(avatarId)
        session.avatarId = avatarId
    }

    func updateProfile(displayName: String, avatarId: String?) {
        sessionStore.saveProfile(displayName: displayName, avatarId: avatarId)
        session.displayName = displayName
        session.avatarId = avatarId
    }

    func saveProfile(displayName: String, avatarId: String?) async -> Result<UserProfileUpdateResult, Error> {
        let res = await api.updateMyProfile(
            baseUrl: session.serverUrl,
            authJwt: session.accessToken,
            displayName: displayName,
            avatarId: avatarId
        )
        if case let .success(saved) = res {
            updateProfile(displayName: saved.displayName, avatarId: saved.avatarId)
        }
        return res
    }

    func push(_ route: AppRoute) {
        if path.last != route {
            path.append(route)
        }
    }

    func pop() {
        if !path.isEmpty {
            path.removeLast()
            pruneStaleTableViewModels()
        }
    }

    func openTable(
        idOrCode: String,
        roomCode: String?,
        tableName: String?,
        numericTableId: Int64? = nil
    ) {
        let cleanId = idOrCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        autoResumedTableInstanceId = nil
        let resolvedNumericId = numericTableId ?? Int64(cleanId)
        if let rc = roomCode?.trimmingCharacters(in: .whitespacesAndNewlines), !rc.isEmpty {
            sessionStore.addRecentRoomCode(rc, serverUrl: session.serverUrl)
            recentCodes = sessionStore.recentRoomCodes(serverUrl: session.serverUrl)
        }
        let trimmedName = tableName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let label = trimmedName.isEmpty ? cleanId : trimmedName
        sessionStore.addRecentTableId(
            cleanId,
            label: label,
            tableId: resolvedNumericId,
            serverUrl: session.serverUrl
        )
        recentTables = sessionStore.recentTableIds(serverUrl: session.serverUrl)

        let route = AppRoute.table(
            tableIdOrCode: cleanId,
            roomCode: roomCode,
            tableName: tableName,
            numericTableId: resolvedNumericId,
            instanceId: UUID().uuidString
        )
        push(route)
        syncActiveTablePersistence()
    }

    func handleSessionInvalidated() {
        for vm in tableViewModels.values {
            vm.cleanup()
        }
        tableViewModels.removeAll()
        unavailableTableInstanceIds.removeAll()
        lastPersistedTableInstanceId = nil
        autoResumedTableInstanceId = nil
        path.removeAll()
        showNotificationsSheet = false
        unreadNotificationsCount = 0
        notifClubs = []
        sessionStore.clearActiveTable(serverUrl: session.serverUrl)
        let next = sessionStore.load()
        session = next
        recentCodes = sessionStore.recentRoomCodes(serverUrl: next.serverUrl)
        recentTables = sessionStore.recentTableIds(serverUrl: next.serverUrl)
    }

    func performSignOutAndSwitchServer(targetServerUrl: String?) {
        let prevServerUrl = session.serverUrl
        let prevAccessToken = session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let prevRefreshToken = session.refreshToken?.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiClient = self.api

        for vm in tableViewModels.values {
            vm.cleanup()
        }
        tableViewModels.removeAll()
        unavailableTableInstanceIds.removeAll()
        lastPersistedTableInstanceId = nil
        autoResumedTableInstanceId = nil
        path.removeAll()
        showNotificationsSheet = false
        unreadNotificationsCount = 0
        notifClubs = []

        if !prevAccessToken.isEmpty {
            PushNotificationCoordinator.shared.unregisterIfSignedOut(
                api: apiClient,
                serverUrl: prevServerUrl,
                accessToken: prevAccessToken
            )
        }

        sessionStore.clearActiveTable(serverUrl: prevServerUrl)
        sessionStore.clearAuth()
        if let targetServerUrl, !targetServerUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sessionStore.saveServerUrl(targetServerUrl)
        }
        let next = sessionStore.load()
        session = next
        recentCodes = sessionStore.recentRoomCodes(serverUrl: next.serverUrl)
        recentTables = sessionStore.recentTableIds(serverUrl: next.serverUrl)

        if !prevAccessToken.isEmpty || (prevRefreshToken?.isEmpty == false) {
            Task.detached(priority: .utility) {
                _ = await apiClient.logout(
                    baseUrl: prevServerUrl,
                    authJwt: prevAccessToken.isEmpty ? nil : prevAccessToken,
                    refreshToken: prevRefreshToken,
                    allSessions: false
                )
            }
        }
    }

    func deleteMyAccount() async -> Result<Void, Error> {
        let current = session
        let res = await api.deleteMyAccount(baseUrl: current.serverUrl, authJwt: current.accessToken)
        if case .success = res {
            for vm in tableViewModels.values {
                vm.cleanup()
            }
            tableViewModels.removeAll()
            unavailableTableInstanceIds.removeAll()
            lastPersistedTableInstanceId = nil
            autoResumedTableInstanceId = nil
            path.removeAll()
            showNotificationsSheet = false
            unreadNotificationsCount = 0
            notifClubs = []
            sessionStore.clearActiveTable(serverUrl: current.serverUrl)
            sessionStore.clearAuth()
            let next = sessionStore.load()
            session = next
            recentCodes = sessionStore.recentRoomCodes(serverUrl: next.serverUrl)
            recentTables = sessionStore.recentTableIds(serverUrl: next.serverUrl)
        }
        return res
    }

    func tableViewModel(
        instanceId: String,
        tableIdOrCode: String,
        roomCode: String?,
        tableName: String?,
        numericTableId: Int64?
    ) -> TableViewModel {
        if let existing = tableViewModels[instanceId] {
            return existing
        }
        let vm = TableViewModel(
            api: api,
            session: session,
            tableIdOrCode: tableIdOrCode,
            roomCode: roomCode,
            initialTableName: tableName,
            initialNumericTableId: numericTableId,
            storeBilling: storeBilling,
            onResolvedTableInfo: { [weak self] resolvedId, resolvedName, resolvedRoomCode in
                guard let self else { return }
                self.sessionStore.addRecentTableId(
                    tableIdOrCode,
                    label: resolvedName,
                    tableId: resolvedId,
                    serverUrl: self.session.serverUrl
                )
                self.recentTables = self.sessionStore.recentTableIds(serverUrl: self.session.serverUrl)
                self.unavailableTableInstanceIds.remove(instanceId)
                let topTableInstanceId = self.path.reversed().compactMap { route -> String? in
                    if case let .table(_, _, _, _, id) = route { return id }
                    return nil
                }.first
                if topTableInstanceId == instanceId && self.isAuthenticated {
                    self.lastPersistedTableInstanceId = instanceId
                    self.sessionStore.saveActiveTable(
                        ActiveTableSession(
                            tableIdOrCode: tableIdOrCode,
                            roomCode: resolvedRoomCode ?? roomCode,
                            tableName: resolvedName,
                            numericTableId: resolvedId
                        ),
                        serverUrl: self.session.serverUrl
                    )
                }
            },
            onTableUnavailable: { [weak self] in
                guard let self else { return }
                self.unavailableTableInstanceIds.insert(instanceId)
                self.syncActiveTablePersistence()
            }
        )
        tableViewModels[instanceId] = vm
        return vm
    }

    func pruneStaleTableViewModels() {
        let activeInstanceIds = Set(path.compactMap { route -> String? in
            if case let .table(_, _, _, _, instanceId) = route {
                return instanceId
            }
            return nil
        })
        for key in Array(tableViewModels.keys) where !activeInstanceIds.contains(key) {
            tableViewModels[key]?.cleanup()
            tableViewModels.removeValue(forKey: key)
        }
        unavailableTableInstanceIds = unavailableTableInstanceIds.intersection(activeInstanceIds)
        if let resumedId = autoResumedTableInstanceId, !activeInstanceIds.contains(resumedId) {
            autoResumedTableInstanceId = nil
        }
        syncActiveTablePersistence()
    }

    private func syncActiveTablePersistence() {
        guard isAuthenticated else {
            lastPersistedTableInstanceId = nil
            return
        }
        let topValidTable: (tableIdOrCode: String, roomCode: String?, tableName: String?, numericTableId: Int64?, instanceId: String)? = path.reversed().compactMap { route in
            guard case let .table(tableIdOrCode, roomCode, tableName, numericTableId, instanceId) = route,
                  !unavailableTableInstanceIds.contains(instanceId)
            else { return nil }
            return (tableIdOrCode, roomCode, tableName, numericTableId, instanceId)
        }.first

        guard let active = topValidTable else {
            lastPersistedTableInstanceId = nil
            sessionStore.clearActiveTable(serverUrl: session.serverUrl)
            return
        }
        if active.instanceId != lastPersistedTableInstanceId {
            lastPersistedTableInstanceId = active.instanceId
            sessionStore.saveActiveTable(
                ActiveTableSession(
                    tableIdOrCode: active.tableIdOrCode,
                    roomCode: active.roomCode,
                    tableName: active.tableName,
                    numericTableId: active.numericTableId
                ),
                serverUrl: session.serverUrl
            )
        }
    }

    private func dismissAutoResumedTableIfSoleRoute() {
        guard let resumedId = autoResumedTableInstanceId,
              path.count == 1,
              case let .table(_, _, _, _, id) = path[0],
              id == resumedId
        else { return }
        autoResumedTableInstanceId = nil
        path.removeAll()
        pruneStaleTableViewModels()
    }

    func handleAppBecameActive() {
        guard isAuthenticated else { return }
        for vm in tableViewModels.values {
            vm.handleForegroundResume()
        }
        PushNotificationCoordinator.shared.requestPermissionAndSync(api: api, session: session)
        refreshNotificationsBadge()
    }

    func openNotifications() {
        guard isAuthenticated else { return }
        PushNotificationCoordinator.shared.requestPermissionAndSync(api: api, session: session)
        showNotificationsSheet = true
        let currentSession = session
        Task {
            let clubsRes = await api.listClubs(
                serverUrl: currentSession.serverUrl,
                token: currentSession.accessToken
            )
            if case let .success(list) = clubsRes {
                notifClubs = list
            }
        }
    }

    func refreshNotificationsBadge() {
        guard isAuthenticated, !session.accessToken.isEmpty else {
            unreadNotificationsCount = 0
            return
        }
        let currentSession = session
        Task {
            let res = await api.listNotifications(
                serverUrl: currentSession.serverUrl,
                token: currentSession.accessToken,
                limit: 20
            )
            if case let .success(body) = res {
                unreadNotificationsCount = body.unreadCount
            }
        }
    }

    func handleNotificationDeepLink(_ target: NotificationDeepLinkTarget) {
        showNotificationsSheet = false
        guard isAuthenticated else { return }
        switch target {
        case let .openTable(tableId):
            if case let .table(existingIdOrCode, _, _, existingNumericId, _) = path.last,
               existingNumericId == tableId || existingIdOrCode == "\(tableId)"
            {
                autoResumedTableInstanceId = nil
                return
            }
            dismissAutoResumedTableIfSoleRoute()
            openTable(
                idOrCode: "\(tableId)",
                roomCode: nil,
                tableName: "Poker Table",
                numericTableId: tableId
            )
        case let .openClubMembers(clubId):
            autoResumedTableInstanceId = nil
            Task {
                await openClubRouteFromNotification(clubId: clubId, openMembers: true, openLedger: false)
            }
        case let .openClubDetail(clubId):
            autoResumedTableInstanceId = nil
            Task {
                await openClubRouteFromNotification(clubId: clubId, openMembers: false, openLedger: false)
            }
        case let .openClubLedger(clubId):
            autoResumedTableInstanceId = nil
            Task {
                await openClubRouteFromNotification(clubId: clubId, openMembers: false, openLedger: true)
            }
        case .openBilling:
            autoResumedTableInstanceId = nil
            path = [.billingRunway]
            pruneStaleTableViewModels()
        case .openClubs:
            autoResumedTableInstanceId = nil
            path = [.clubs]
            pruneStaleTableViewModels()
        case .openLobby:
            autoResumedTableInstanceId = nil
            path.removeAll()
            pruneStaleTableViewModels()
        }
    }

    private func openClubRouteFromNotification(
        clubId: Int64,
        openMembers: Bool,
        openLedger: Bool
    ) async {
        var resolvedClub = notifClubs.first(where: { $0.clubId == clubId })
        if resolvedClub == nil {
            let res = await api.listClubs(serverUrl: session.serverUrl, token: session.accessToken)
            if case let .success(list) = res {
                notifClubs = list
                resolvedClub = list.first(where: { $0.clubId == clubId })
            }
        }
        guard let club = resolvedClub else {
            path = [.clubs]
            pruneStaleTableViewModels()
            return
        }
        let detailRoute = AppRoute.clubDetail(
            clubId: club.clubId,
            clubName: club.name,
            role: club.role,
            status: club.status,
            nickname: club.nickname,
            initialOpenMembers: openMembers
        )
        if openLedger {
            path = [.clubs, detailRoute, .clubLedger(clubId: club.clubId, clubName: club.name)]
        } else {
            path = [.clubs, detailRoute]
        }
        pruneStaleTableViewModels()
    }
}

struct MainNavigationView: View {
    @ObservedObject var coordinator: AppCoordinator
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if !coordinator.isAuthenticated {
                AuthScreen(
                    api: coordinator.api,
                    initialServerUrl: coordinator.session.serverUrl,
                    onServerUrlChanged: { normalized in
                        coordinator.updateServerUrl(normalized)
                    },
                    onAuthenticated: { authed in
                        coordinator.completeAuthentication(authed)
                    }
                )
            } else {
                NavigationStack(path: $coordinator.path) {
                    LobbyScreen(
                        api: coordinator.api,
                        session: coordinator.session,
                        userPrefs: coordinator.userPrefs,
                        recentCodes: coordinator.recentCodes,
                        recentTables: coordinator.recentTables,
                        unreadNotificationsCount: coordinator.unreadNotificationsCount,
                        onOpenNotifications: {
                            coordinator.openNotifications()
                        },
                        onProfileUpdated: { nextName, newAvatarId in
                            coordinator.updateProfile(displayName: nextName, avatarId: newAvatarId)
                        },
                        onSaveProfile: { nextName, chosenAvatar in
                            await coordinator.saveProfile(displayName: nextName, avatarId: chosenAvatar)
                        },
                        onOpenTable: { idOrCode, code, tableName, numericTableId in
                            coordinator.openTable(
                                idOrCode: idOrCode,
                                roomCode: code,
                                tableName: tableName,
                                numericTableId: numericTableId
                            )
                        },
                        onOpenClubs: { coordinator.push(.clubs) },
                        onSelectClub: { club in
                            coordinator.push(
                                .clubDetail(
                                    clubId: club.clubId,
                                    clubName: club.name,
                                    role: club.role,
                                    status: club.status,
                                    nickname: club.nickname,
                                    initialOpenMembers: false
                                )
                            )
                        },
                        onOpenBilling: { coordinator.push(.billingRunway) },
                        onOpenGrievance: { coordinator.push(.grievance(initialCategory: "Gameplay")) },
                        onOpenHandHistory: { idOrCode, tableName in
                            coordinator.push(.tableHands(tableIdOrCode: idOrCode, tableName: tableName))
                        },
                        onOpenTableLedger: { idOrCode, tableName in
                            coordinator.push(.tableLedger(tableIdOrCode: idOrCode, tableName: tableName))
                        },
                        onSwitchServer: { targetUrl in
                            coordinator.performSignOutAndSwitchServer(targetServerUrl: targetUrl)
                        },
                        onSignOut: {
                            coordinator.performSignOutAndSwitchServer(targetServerUrl: nil)
                        },
                        onDeleteAccount: {
                            await coordinator.deleteMyAccount()
                        }
                    )
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: AppRoute.self) { route in
                        destinationView(for: route)
                            .toolbar(.hidden, for: .navigationBar)
                    }
                }
                .sheet(isPresented: $coordinator.showNotificationsSheet) {
                    NotificationsSheetView(
                        api: coordinator.api,
                        session: coordinator.session,
                        clubs: coordinator.notifClubs,
                        onUnreadCountChanged: { coordinator.unreadNotificationsCount = $0 },
                        onOpenNotification: { item in
                            let target = resolveNotificationDeepLink(
                                kind: item.kind,
                                clubId: item.clubId,
                                tableId: item.tableId
                            )
                            coordinator.handleNotificationDeepLink(target)
                        },
                        onDismiss: { coordinator.showNotificationsSheet = false }
                    )
                }
                .onChange(of: coordinator.path) { _, _ in
                    coordinator.pruneStaleTableViewModels()
                }
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .tint(PokerColors.gold)
        .onChange(of: scenePhase, initial: true) { _, newPhase in
            if newPhase == .active {
                coordinator.handleAppBecameActive()
            }
        }
    }

    @ViewBuilder
    private func destinationView(for route: AppRoute) -> some View {
        switch route {
        case .clubs:
            ClubsScreen(
                api: coordinator.api,
                session: coordinator.session,
                sessionStore: coordinator.sessionStore,
                userPrefs: coordinator.userPrefs,
                initialInviteCode: coordinator.pendingInviteCode,
                unreadNotificationsCount: coordinator.unreadNotificationsCount,
                onOpenNotifications: {
                    coordinator.openNotifications()
                },
                onConsumeInviteCode: { coordinator.consumeInviteCode() },
                onSelectClub: { club in
                    coordinator.push(
                        .clubDetail(
                            clubId: club.clubId,
                            clubName: club.name,
                            role: club.role,
                            status: club.status,
                            nickname: club.nickname,
                            initialOpenMembers: false
                        )
                    )
                },
                onOpenClubTable: { tableId, tableName in
                    coordinator.openTable(
                        idOrCode: String(tableId),
                        roomCode: nil,
                        tableName: tableName,
                        numericTableId: tableId
                    )
                },
                onOpenClubLedger: { clubId, clubName in
                    coordinator.push(.clubLedger(clubId: clubId, clubName: clubName))
                },
                onBack: { coordinator.pop() }
            )

        case let .clubDetail(clubId, clubName, role, status, nickname, initialOpenMembers):
            ClubDetailScreen(
                api: coordinator.api,
                session: coordinator.session,
                userPrefs: coordinator.userPrefs,
                club: ClubSummary(
                    clubId: clubId,
                    name: clubName,
                    role: role,
                    nickname: nickname,
                    status: status
                ),
                initialOpenMembers: initialOpenMembers,
                onOpenTable: { tableId, tableName in
                    coordinator.openTable(
                        idOrCode: String(tableId),
                        roomCode: nil,
                        tableName: tableName,
                        numericTableId: tableId
                    )
                },
                onOpenTableLedger: { idOrCode, tableName in
                    coordinator.push(.tableLedger(tableIdOrCode: idOrCode, tableName: tableName))
                },
                onOpenHandHistory: { idOrCode, tableName in
                    coordinator.push(.tableHands(tableIdOrCode: idOrCode, tableName: tableName))
                },
                onOpenClubLedger: { cid, cname in
                    coordinator.push(.clubLedger(clubId: cid, clubName: cname))
                },
                onClubDeleted: { coordinator.pop() },
                onBack: { coordinator.pop() }
            )

        case let .clubLedger(clubId, clubName):
            ClubLedgerScreen(
                api: coordinator.api,
                session: coordinator.session,
                clubId: clubId,
                clubName: clubName,
                onOpenTableLedger: { idOrCode, tableName in
                    coordinator.push(.tableLedger(tableIdOrCode: idOrCode, tableName: tableName))
                },
                onOpenHandHistory: { idOrCode, tableName in
                    coordinator.push(.tableHands(tableIdOrCode: idOrCode, tableName: tableName))
                },
                onBack: { coordinator.pop() }
            )

        case let .table(tableIdOrCode, roomCode, tableName, numericTableId, instanceId):
            let vm = coordinator.tableViewModel(
                instanceId: instanceId,
                tableIdOrCode: tableIdOrCode,
                roomCode: roomCode,
                tableName: tableName,
                numericTableId: numericTableId
            )
            TableScreen(
                viewModel: vm,
                heroDisplayName: coordinator.session.displayName,
                currentAvatarId: coordinator.session.avatarId,
                onSaveProfile: { nextName, chosenAvatar in
                    await coordinator.saveProfile(displayName: nextName, avatarId: chosenAvatar)
                },
                onOpenHandHistory: { idOrCode, tName in
                    coordinator.push(.tableHands(tableIdOrCode: idOrCode, tableName: tName))
                },
                onOpenTableLedger: { idOrCode, tName in
                    coordinator.push(.tableLedger(tableIdOrCode: idOrCode, tableName: tName))
                },
                onOpenGrievance: {
                    coordinator.push(.grievance(initialCategory: "Gameplay"))
                },
                onLeaveTable: {
                    coordinator.pop()
                }
            )

        case let .tableHands(tableIdOrCode, tableName):
            HandHistoryScreen(
                api: coordinator.api,
                session: coordinator.session,
                tableIdOrCode: tableIdOrCode,
                tableName: tableName,
                onOpenReplay: { handId in
                    coordinator.push(.handReplay(handId: handId, shareSlug: nil))
                },
                onBack: { coordinator.pop() }
            )

        case let .tableLedger(tableIdOrCode, tableName):
            TableLedgerScreen(
                api: coordinator.api,
                session: coordinator.session,
                tableIdOrCode: tableIdOrCode,
                initialTableName: tableName,
                onOpenHandHistory: { idOrCode, tName in
                    coordinator.push(.tableHands(tableIdOrCode: idOrCode, tableName: tName))
                },
                onBack: { coordinator.pop() }
            )

        case let .handReplay(handId, shareSlug):
            HandReplayScreen(
                api: coordinator.api,
                session: coordinator.session,
                handId: handId,
                shareSlug: shareSlug,
                onBack: { coordinator.pop() }
            )

        case .billingRunway:
            BillingRunwayScreen(
                api: coordinator.api,
                session: coordinator.session,
                storeBilling: coordinator.storeBilling,
                onBack: { coordinator.pop() }
            )

        case let .grievance(initialCategory):
            GrievanceScreen(
                api: coordinator.api,
                session: coordinator.session,
                initialCategory: initialCategory,
                onBack: { coordinator.pop() }
            )
        }
    }
}
