import ClubPokerCore
import Combine
import Sentry
import SwiftUI
import UIKit

enum AppRoute: Hashable, Sendable {
    case clubs
    case clubDetail(clubId: Int64, clubName: String, role: String, status: String, nickname: String, initialOpenMembers: Bool)
    case tournamentLobby(clubId: Int64, clubName: String, tournamentId: Int64, isAdminOrManager: Bool, inviteCode: String? = nil, initialOpenPlayers: Bool = false)
    case combinedLedger(clubId: Int64, clubName: String, tableIds: [Int64])
    case table(tableIdOrCode: String, roomCode: String?, tableName: String?, numericTableId: Int64?, instanceId: String)
    case tableHands(tableIdOrCode: String, tableName: String)
    case tableLedger(tableIdOrCode: String, tableName: String)
    case handReplay(handId: Int64?, shareSlug: String?)
    case billingRunway
    case grievance(initialCategory: String)
    case playerStats
    case savedHands
}

@MainActor
final class AppCoordinator: ObservableObject {
    let api: PokerApiClient
    let sessionStore: SessionStore
    let sessionCoordinator: AuthSessionCoordinator
    let userPrefs: UserPreferencesStore
    let storeBilling: StoreKitBillingService
    let remoteConfigStore: RemoteConfigStore
    let biometricLock: BiometricLockController

    @Published var session: UserSession
    @Published var remoteConfig: RemoteConfig = .default
    @Published var dismissedSoftUpdateBuild: Int = 0
    @Published var recentCodes: [String]
    @Published var recentTables: [RecentTableEntry]
    @Published var path: [AppRoute] = []
    lazy var popGestureDelegate: NavigationPopGestureDelegate = NavigationPopGestureDelegate(
        currentTopRoute: { [weak self] in self?.path.last }
    )
    @Published var pendingInviteCode: String?
    @Published var pendingTableCode: String?
    @Published var pendingTournamentCode: String?
    @Published var pendingGameScheduleCode: String?
    @Published var activeGameInvite: ScheduleInviteDetailResponse?
    @Published var pendingNotificationTarget: NotificationDeepLinkTarget?
    @Published var tournamentLobbyFocusNonce: Int = 0
    @Published var tournamentLobbyFocusClubId: Int64 = 0
    @Published var tournamentLobbyFocusTournamentId: Int64 = 0
    @Published var tournamentLobbyFocusOpenPlayers: Bool = false
    @Published var pendingHandShareSlug: String?
    @Published var unreadNotificationsCount: Int = 0
    @Published var showNotificationsSheet: Bool = false
    @Published var lobbyNotice: String? = nil
    @Published var deepLinkErrorBanner: String? = nil
    @Published var notifClubs: [ClubSummary] = []
    @Published var activeSeatedBanner: SeatedTableBannerState?
    @Published var dismissedSeatedBannerKey: String?

    var visibleSeatedBanner: SeatedTableBannerState? {
        guard let banner = activeSeatedBanner else { return nil }
        if banner.tableIdOrCode == dismissedSeatedBannerKey {
            return nil
        }
        if banner.isHeroTurn {
            return banner
        }
        if case .tournamentLobby = path.last {
            return banner
        }
        if case .table = path.last {
            return banner
        }
        return nil
    }

    func dismissSeatedBanner() {
        guard let banner = activeSeatedBanner else { return }
        dismissedSeatedBannerKey = banner.tableIdOrCode
    }

    private var tableViewModels: [String: TableViewModel] = [:]
    private var tableObservers: [String: AnyCancellable] = [:]
    private var retainedTableRoutes: [String: AppRoute] = [:]
    private var serverSeatedFallback: ActiveTableView?
    private var unavailableTableInstanceIds: Set<String> = []
    private var lastPersistedTableInstanceId: String?
    private var autoResumedTableInstanceId: String?
    private var biometricLockCancellable: AnyCancellable?

    init(
        api: PokerApiClient = PokerApiClient(),
        sessionStore: SessionStore = SessionStore(),
        userPrefs: UserPreferencesStore = UserPreferencesStore(),
        storeBilling: StoreKitBillingService? = nil,
        biometricAuthenticator: (any BiometricAuthenticating)? = nil
    ) {
        self.api = api
        self.sessionStore = sessionStore
        self.sessionCoordinator = AuthSessionCoordinator(api: api, sessionStore: sessionStore)
        self.userPrefs = userPrefs
        self.storeBilling = storeBilling ?? StoreKitBillingService(api: api)
        self.remoteConfigStore = RemoteConfigStore()
        let loaded: UserSession
        #if DEBUG
        if let e2eServerUrl = Self.parseE2EServerUrlArgument() {
            let existing = sessionStore.load()
            if ServerEnvironment.normalizeKey(existing.serverUrl) != ServerEnvironment.normalizeKey(e2eServerUrl) {
                let fresh = UserSession(serverUrl: e2eServerUrl)
                sessionStore.save(fresh)
                loaded = fresh
            } else {
                loaded = existing
            }
        } else {
            loaded = sessionStore.load()
        }
        #else
        loaded = sessionStore.load()
        #endif
        self.session = loaded
        self.biometricLock = BiometricLockController(
            authenticator: biometricAuthenticator ?? LAContextBiometricAuthenticator(),
            initialAuthenticated: loaded.isSignedIn && loaded.ageVerified,
            initialEnabled: userPrefs.isBiometricAppLockEnabled()
        )
        let initialRemoteConfig = self.remoteConfigStore.loadForServer(loaded.serverUrl)
        self.remoteConfig = initialRemoteConfig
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

        self.biometricLockCancellable = self.biometricLock.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        self.applyRemoteConfigSentryTags(initialRemoteConfig)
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
                    if !strongSelf.biometricLock.state.isBlocking {
                        PushNotificationCoordinator.shared.requestPermissionAndSync(
                            api: strongSelf.api,
                            session: updated
                        )
                    }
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
            if !biometricLock.state.isBlocking {
                PushNotificationCoordinator.shared.requestPermissionAndSync(api: api, session: session)
            }
            refreshNotificationsBadge()
        }
        Task { [weak self] in
            guard let self else { return }
            let previousSkus = self.remoteConfig.billing.packSkus
            let updated = await self.remoteConfigStore.refresh(api: self.api, serverUrl: loaded.serverUrl, force: false)
            self.remoteConfig = updated
            self.applyRemoteConfigSentryTags(updated)
            if updated.billing.packSkus != previousSkus && !updated.billing.packSkus.isEmpty {
                await self.storeBilling.loadProducts(skus: updated.billing.packSkus)
            }
        }
        PushNotificationCoordinator.shared.onNotificationTappedId = { [weak self] notifId in
            Task { @MainActor in
                self?.markPushNotificationRead(notificationId: notifId)
            }
        }
        PushNotificationCoordinator.shared.onNotificationTap = { [weak self] target in
            Task { @MainActor in
                self?.pendingNotificationTarget = target
            }
        }
    }

    #if DEBUG
    private static func parseE2EServerUrlArgument() -> String? {
        let args = CommandLine.arguments
        guard let idx = args.firstIndex(of: "--e2e-server-url"), idx + 1 < args.count else {
            return nil
        }
        let raw = args[idx + 1].trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = raw.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else {
            return nil
        }
        guard case let .success(normalized) = ServerEnvironment.normalizeAndValidateServerUrl(raw) else {
            return nil
        }
        return normalized
    }
    #endif

    func refreshRemoteConfig(force: Bool = false) {
        let currentServerUrl = session.serverUrl
        Task { [weak self] in
            guard let self else { return }
            let previousSkus = self.remoteConfig.billing.packSkus
            let updated = await self.remoteConfigStore.refresh(api: self.api, serverUrl: currentServerUrl, force: force)
            self.remoteConfig = updated
            self.applyRemoteConfigSentryTags(updated)
            if updated.billing.packSkus != previousSkus && !updated.billing.packSkus.isEmpty {
                await self.storeBilling.loadProducts(skus: updated.billing.packSkus)
            }
        }
    }

    private func applyRemoteConfigSentryTags(_ config: RemoteConfig) {
        let tags = SentryScrubber.remoteConfigTags(for: config)
        SentrySDK.configureScope { scope in
            for (key, value) in tags {
                scope.setTag(value: value, key: key)
            }
        }
    }

    func dismissSoftUpdate(recommendedBuild: Int) {
        dismissedSoftUpdateBuild = recommendedBuild
        remoteConfigStore.dismissSoftUpdate(recommendedBuild)
    }

    func startBillingRecoveryIfAuthenticated() {
        guard isAuthenticated else { return }
        let currentSession = session
        let dynamicSkus = remoteConfig.billing.packSkus.isEmpty ? nil : remoteConfig.billing.packSkus
        Task { [weak self] in
            guard let self, self.isAuthenticated else { return }
            await self.storeBilling.loadProducts(skus: dynamicSkus)
            await self.storeBilling.recoverUnfinishedTransactions(session: currentSession)
        }
    }

    var pendingLinkContext: String? {
        if let slug = pendingHandShareSlug, !slug.isEmpty {
            return "Sign in to view shared hand"
        }
        if let code = pendingTournamentCode, !code.isEmpty {
            return "Sign in to join Tournament • \(code)"
        }
        if let code = pendingGameScheduleCode, !code.isEmpty {
            return "Sign in to RSVP to Game • \(code)"
        }
        if let code = pendingTableCode, !code.isEmpty {
            return "Sign in to join Table • \(code)"
        }
        if let code = pendingInviteCode, !code.isEmpty {
            return "Sign in to join Club • \(code)"
        }
        return nil
    }

    var isAuthenticated: Bool {
        session.isSignedIn && session.ageVerified
    }

    private var canProcessInteractiveRoutes: Bool {
        isAuthenticated && !biometricLock.state.isBlocking
    }

    func handleIncomingURL(_ url: URL) {
        if url.scheme?.lowercased() == "clubpoker", url.host?.lowercased() == "auth" {
            return
        }
        if let slug = extractSharedHandSlug(url.absoluteString), !slug.isEmpty {
            if canProcessInteractiveRoutes {
                pendingHandShareSlug = nil
                dismissAutoResumedTableIfSoleRoute()
                push(.handReplay(handId: nil, shareSlug: slug))
            } else {
                pendingHandShareSlug = slug
            }
            return
        }
        if let tourneyCode = extractTournamentInviteCode(url.absoluteString), !tourneyCode.isEmpty {
            if canProcessInteractiveRoutes {
                pendingTournamentCode = nil
                dismissAutoResumedTableIfSoleRoute()
                openTournamentByInviteCode(tourneyCode)
            } else {
                pendingTournamentCode = tourneyCode
            }
            return
        }
        if let gameCode = extractGameScheduleInviteCode(url.absoluteString), !gameCode.isEmpty {
            if canProcessInteractiveRoutes {
                pendingGameScheduleCode = nil
                openGameScheduleByInviteCode(gameCode)
            } else {
                pendingGameScheduleCode = gameCode
            }
            return
        }
        if let tableCode = extractTableRoomCode(url.absoluteString), !tableCode.isEmpty {
            if canProcessInteractiveRoutes {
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
        if canProcessInteractiveRoutes && path.last != .clubs {
            dismissAutoResumedTableIfSoleRoute()
            path.append(.clubs)
        }
    }

    func openTournamentByInviteCode(_ code: String) {
        Task {
            let res = await api.resolveTournamentInvite(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                inviteCode: code
            )
            if case let .success(lobby) = res {
                deepLinkErrorBanner = nil
                push(.tournamentLobby(
                    clubId: lobby.clubId,
                    clubName: lobby.clubName ?? "Club",
                    tournamentId: lobby.id,
                    isAdminOrManager: lobby.isDirector,
                    inviteCode: code
                ))
            } else {
                deepLinkErrorBanner = "Tournament invite link is expired or disabled."
            }
        }
    }

    func openGameScheduleByInviteCode(_ code: String) {
        Task {
            let res = await api.getScheduleByInvite(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                inviteCode: code
            )
            switch res {
            case let .success(detail):
                deepLinkErrorBanner = nil
                activeGameInvite = detail
            case let .failure(err):
                deepLinkErrorBanner = err.userFriendlyMessage(fallback: "Scheduled game invite link is expired or unavailable.")
            }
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
        biometricLock.onInteractiveLoginCompleted()
        consumePendingDeepLinksIfReady()
        startBillingRecoveryIfAuthenticated()
        PushNotificationCoordinator.shared.requestPermissionAndSync(api: api, session: authed)
        refreshNotificationsBadge()
    }

    func handleUnlocked() {
        guard isAuthenticated, !biometricLock.state.isBlocking else { return }
        handleAppBecameActive()
        refreshSeatedTableFromServer()
        refreshRemoteConfig(force: false)
        if let target = pendingNotificationTarget {
            pendingNotificationTarget = nil
            handleNotificationDeepLink(target)
        }
        consumePendingDeepLinksIfReady()
    }

    private func consumePendingDeepLinksIfReady() {
        guard canProcessInteractiveRoutes else { return }
        if let pendingSlug = pendingHandShareSlug, !pendingSlug.isEmpty {
            pendingHandShareSlug = nil
            dismissAutoResumedTableIfSoleRoute()
            push(.handReplay(handId: nil, shareSlug: pendingSlug))
        } else if let pendingTourney = pendingTournamentCode, !pendingTourney.isEmpty {
            pendingTournamentCode = nil
            dismissAutoResumedTableIfSoleRoute()
            openTournamentByInviteCode(pendingTourney)
        } else if let pendingGame = pendingGameScheduleCode, !pendingGame.isEmpty {
            pendingGameScheduleCode = nil
            openGameScheduleByInviteCode(pendingGame)
        } else if let pendingTable = pendingTableCode, !pendingTable.isEmpty {
            pendingTableCode = nil
            dismissAutoResumedTableIfSoleRoute()
            openTable(
                idOrCode: pendingTable,
                roomCode: pendingTable,
                tableName: nil,
                numericTableId: Int64(pendingTable)
            )
        } else if let pending = pendingInviteCode, !pending.isEmpty, path.last != .clubs {
            dismissAutoResumedTableIfSoleRoute()
            path.append(.clubs)
        }
    }

    func updateAvatarId(_ avatarId: String?) {
        sessionStore.saveAvatarId(avatarId)
        session.avatarId = avatarId
    }

    func setBiometricLockEnabled(_ enabled: Bool) {
        if enabled {
            biometricLock.requestEnable { [weak self] in
                self?.userPrefs.setBiometricAppLockEnabled(true)
            }
        } else {
            biometricLock.requestDisable { [weak self] in
                self?.userPrefs.setBiometricAppLockEnabled(false)
            }
        }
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
            switch route {
            case let .clubDetail(clubId, _, _, _, _, _):
                markContextNotificationsRead(clubId: clubId)
            case let .tournamentLobby(clubId, _, tournamentId, _, _, _):
                markContextNotificationsRead(clubId: clubId, tournamentId: tournamentId)
            case let .table(_, _, _, numericTableId, _):
                if let tid = numericTableId, tid > 0 {
                    markContextNotificationsRead(tableId: tid)
                }
            default:
                break
            }
        }
    }

    func pop() {
        if !path.isEmpty {
            path.removeLast()
            pruneStaleTableViewModels()
        }
    }

    func cleanupClosedTable(tableId: Int64) {
        let matchingIds = tableViewModels.compactMap { key, vm -> String? in
            if vm.uiState.numericTableId == tableId || Int64(vm.uiState.tableIdOrCode) == tableId {
                return key
            }
            return nil
        }
        for key in matchingIds {
            tableViewModels[key]?.cleanup()
            tableViewModels.removeValue(forKey: key)
            retainedTableRoutes.removeValue(forKey: key)
            tableObservers.removeValue(forKey: key)?.cancel()
            unavailableTableInstanceIds.remove(key)
        }
        syncActiveTablePersistence()
        refreshSeatedBanner()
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
        if let tid = resolvedNumericId, tid > 0 {
            markContextNotificationsRead(tableId: tid)
        }
        if let existingPair = tableViewModels.first(where: { _, vm in
            !vm.uiState.tableTerminated && (
                (resolvedNumericId != nil && vm.uiState.numericTableId == resolvedNumericId) ||
                vm.uiState.roomCode?.caseInsensitiveCompare(cleanId) == .orderedSame
            )
        }) {
            let existingId = existingPair.key
            if let idx = path.lastIndex(where: {
                if case let .table(_, _, _, _, inst) = $0 { return inst == existingId }
                return false
            }) {
                path.removeLast(path.count - 1 - idx)
                refreshSeatedBanner()
                return
            }
            if let existingRoute = retainedTableRoutes[existingId] {
                push(existingRoute)
                refreshSeatedBanner()
                return
            }
        }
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

    private func resetSessionState(serverUrl: String, pushUnregisterAccessToken: String? = nil) {
        for vm in tableViewModels.values {
            vm.cleanup()
        }
        tableViewModels.removeAll()
        tableObservers.values.forEach { $0.cancel() }
        tableObservers.removeAll()
        retainedTableRoutes.removeAll()
        serverSeatedFallback = nil
        activeSeatedBanner = nil
        unavailableTableInstanceIds.removeAll()
        lastPersistedTableInstanceId = nil
        autoResumedTableInstanceId = nil
        path.removeAll()
        showNotificationsSheet = false
        unreadNotificationsCount = 0
        notifClubs = []
        PushNotificationCoordinator.shared.unregisterIfSignedOut(
            api: api,
            serverUrl: serverUrl,
            accessToken: pushUnregisterAccessToken ?? ""
        )
    }

    func handleSessionInvalidated() {
        let prevServerUrl = session.serverUrl
        biometricLock.onLoggedOut()
        resetSessionState(serverUrl: prevServerUrl)
        sessionStore.clearActiveTable(serverUrl: prevServerUrl)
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

        biometricLock.onLoggedOut()
        resetSessionState(
            serverUrl: prevServerUrl,
            pushUnregisterAccessToken: prevAccessToken.isEmpty ? nil : prevAccessToken
        )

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
            biometricLock.onLoggedOut()
            resetSessionState(serverUrl: current.serverUrl)
            sessionStore.clearActiveTable(serverUrl: current.serverUrl)
            sessionStore.clearAuth()
            InstallDeviceIdentity.rotateInstallDeviceId()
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
            },
            onTournamentTableMoved: { [weak self] move, tournamentId, tournamentName, clubId in
                guard let self else { return }
                self.handleTournamentTableMoved(
                    fromInstanceId: instanceId,
                    move: move,
                    tournamentId: tournamentId,
                    tournamentName: tournamentName,
                    clubId: clubId
                )
            }
        )
        tableViewModels[instanceId] = vm
        retainedTableRoutes[instanceId] = .table(
            tableIdOrCode: tableIdOrCode,
            roomCode: roomCode,
            tableName: tableName,
            numericTableId: numericTableId,
            instanceId: instanceId
        )
        tableObservers[instanceId] = vm.$uiState
            .map { st -> (Bool, Bool, Bool, String, Int) in
                (st.heroSeat != nil, st.isHeroTurn, st.tableTerminated, st.tableName, st.isHeroTurn && st.turnRemainingMs > 0 ? (st.turnRemainingMs + 999) / 1000 : 0)
            }
            .removeDuplicates { $0 == $1 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshSeatedBanner()
            }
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
            if let vm = tableViewModels[key],
               !vm.uiState.tableTerminated,
               !vm.uiState.isQuickSeat,
               vm.uiState.heroSeat != nil {
                continue
            }
            if let vm = tableViewModels[key] {
                let st = vm.uiState
                if let fb = serverSeatedFallback,
                   fb.tableId == st.numericTableId || (fb.roomCode != nil && fb.roomCode == st.roomCode) {
                    serverSeatedFallback = nil
                }
                vm.cleanup()
            }
            tableViewModels.removeValue(forKey: key)
            tableObservers[key]?.cancel()
            tableObservers.removeValue(forKey: key)
            retainedTableRoutes.removeValue(forKey: key)
        }
        unavailableTableInstanceIds = unavailableTableInstanceIds.intersection(activeInstanceIds)
        if let resumedId = autoResumedTableInstanceId, !activeInstanceIds.contains(resumedId) {
            autoResumedTableInstanceId = nil
        }
        syncActiveTablePersistence()
        refreshSeatedBanner()
        if case .table = path.last {
            // Currently viewing a table
        } else if serverSeatedFallback != nil {
            refreshSeatedTableFromServer()
        }
    }

    private func handleTournamentTableMoved(
        fromInstanceId: String,
        move: TournamentTableMovedPayload,
        tournamentId: Int64,
        tournamentName: String?,
        clubId: Int64?
    ) {
        let newTableId = move.toTableId
        guard newTableId > 0 else { return }
        let targetName = move.isFinalTable
            ? "\(tournamentName ?? "Tournament") • Final Table"
            : "\(tournamentName ?? "Tournament") • Table \(move.toTableNumber)"
        let newInstanceId = UUID().uuidString
        let newRoute = AppRoute.table(
            tableIdOrCode: String(newTableId),
            roomCode: nil,
            tableName: targetName,
            numericTableId: newTableId,
            instanceId: newInstanceId
        )

        let newVm = tableViewModel(
            instanceId: newInstanceId,
            tableIdOrCode: String(newTableId),
            roomCode: nil,
            tableName: targetName,
            numericTableId: newTableId
        )
        newVm.showNotice(move.bannerMessage)

        if let idx = path.lastIndex(where: {
            if case let .table(_, _, _, _, inst) = $0 { return inst == fromInstanceId }
            return false
        }) {
            path[idx] = newRoute
            tableViewModels[fromInstanceId]?.cleanup()
            tableViewModels.removeValue(forKey: fromInstanceId)
            tableObservers[fromInstanceId]?.cancel()
            tableObservers.removeValue(forKey: fromInstanceId)
            retainedTableRoutes.removeValue(forKey: fromInstanceId)
            unavailableTableInstanceIds.remove(fromInstanceId)
        } else {
            tableViewModels[fromInstanceId]?.cleanup()
            tableViewModels.removeValue(forKey: fromInstanceId)
            tableObservers[fromInstanceId]?.cancel()
            tableObservers.removeValue(forKey: fromInstanceId)
            retainedTableRoutes.removeValue(forKey: fromInstanceId)
            unavailableTableInstanceIds.remove(fromInstanceId)
            retainedTableRoutes[newInstanceId] = newRoute
        }
        syncActiveTablePersistence()
        refreshSeatedBanner()
    }

    func refreshSeatedBanner() {
        var activeViewingInstanceId: String? = nil
        if case let .table(_, _, _, _, inst) = path.last {
            activeViewingInstanceId = inst
            if let activeVm = tableViewModels[inst], activeVm.uiState.heroSeat != nil && !activeVm.uiState.tableTerminated {
                if activeSeatedBanner != nil {
                    activeSeatedBanner = nil
                }
                dismissedSeatedBannerKey = nil
                return
            }
        }
        let activeRouteIds = Set(path.compactMap { route -> String? in
            if case let .table(_, _, _, _, instanceId) = route { return instanceId }
            return nil
        })
        for key in Array(tableViewModels.keys) where !activeRouteIds.contains(key) {
            if let vm = tableViewModels[key],
               vm.uiState.tableTerminated || vm.uiState.heroSeat == nil {
                let st = vm.uiState
                if let fb = serverSeatedFallback,
                   fb.tableId == st.numericTableId || (fb.roomCode != nil && fb.roomCode == st.roomCode) {
                    serverSeatedFallback = nil
                }
                vm.cleanup()
                tableViewModels.removeValue(forKey: key)
                tableObservers[key]?.cancel()
                tableObservers.removeValue(forKey: key)
                retainedTableRoutes.removeValue(forKey: key)
            }
        }
        let seatedPairs = tableViewModels.filter { key, vm in
            key != activeViewingInstanceId && !vm.uiState.tableTerminated && !vm.uiState.isQuickSeat && vm.uiState.heroSeat != nil
        }
        if let chosen = seatedPairs.first(where: { $0.value.uiState.isHeroTurn }) ?? seatedPairs.first {
            let st = chosen.value.uiState
            let route = retainedTableRoutes[chosen.key]
            let fallbackCode: String = {
                if let route, case let .table(code, _, _, _, _) = route { return code }
                return st.roomCode ?? st.numericTableId.map(String.init) ?? st.tableIdOrCode
            }()
            let fallbackRoom: String? = {
                if let route, case let .table(_, rc, _, _, _) = route { return rc ?? st.roomCode }
                return st.roomCode
            }()
            let cleanName = st.tableName.trimmingCharacters(in: .whitespacesAndNewlines)
            let nextBanner = SeatedTableBannerState(
                instanceId: chosen.key,
                tableIdOrCode: fallbackCode,
                roomCode: fallbackRoom,
                tableName: cleanName.isEmpty ? "Poker Table" : cleanName,
                numericTableId: st.numericTableId,
                isHeroTurn: st.isHeroTurn,
                turnRemainingSecs: st.isHeroTurn && st.turnRemainingMs > 0 ? (st.turnRemainingMs + 999) / 1000 : nil
            )
            if !nextBanner.isHeroTurn {
                dismissedSeatedBannerKey = nil
            }
            if activeSeatedBanner != nextBanner {
                activeSeatedBanner = nextBanner
            }
            return
        }
        if let fb = serverSeatedFallback, fb.isHeroSeated, !fb.terminating {
            let nextBanner = SeatedTableBannerState(
                instanceId: nil,
                tableIdOrCode: fb.roomCode ?? String(fb.tableId),
                roomCode: fb.roomCode,
                tableName: fb.tableName,
                numericTableId: fb.tableId,
                isHeroTurn: fb.isHeroTurn,
                turnRemainingSecs: nil
            )
            if !nextBanner.isHeroTurn {
                dismissedSeatedBannerKey = nil
            }
            if activeSeatedBanner != nextBanner {
                activeSeatedBanner = nextBanner
            }
            return
        }
        if activeSeatedBanner != nil {
            activeSeatedBanner = nil
        }
        dismissedSeatedBannerKey = nil
    }

    func returnToSeatedTable() {
        guard let banner = activeSeatedBanner else { return }
        if let id = banner.instanceId,
           let idx = path.lastIndex(where: {
               if case let .table(_, _, _, _, inst) = $0 { return inst == id }
               return false
           }) {
            path.removeLast(path.count - 1 - idx)
            refreshSeatedBanner()
            return
        }
        if let id = banner.instanceId, let route = retainedTableRoutes[id] {
            push(route)
            refreshSeatedBanner()
            return
        }
        openTable(
            idOrCode: banner.tableIdOrCode,
            roomCode: banner.roomCode,
            tableName: banner.tableName,
            numericTableId: banner.numericTableId
        )
    }

    func refreshSeatedTableFromServer() {
        guard isAuthenticated else { return }
        let serverUrl = session.serverUrl
        let token = session.accessToken
        Task {
            if case let .success(tables) = await api.listActiveTables(baseUrl: serverUrl, authJwt: token) {
                await MainActor.run {
                    self.serverSeatedFallback = tables.first(where: { $0.isHeroTurn }) ?? tables.first(where: { $0.isHeroSeated })
                    self.refreshSeatedBanner()
                }
            }
        }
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

    func markPushNotificationRead(notificationId: Int64) {
        guard isAuthenticated, !session.accessToken.isEmpty, notificationId > 0 else { return }
        let currentSession = session
        Task {
            let res = await api.markNotificationsRead(
                serverUrl: currentSession.serverUrl,
                token: currentSession.accessToken,
                notificationIds: [notificationId]
            )
            if case let .success(unread) = res {
                unreadNotificationsCount = unread
            }
            refreshNotificationsBadge()
        }
    }

    func markContextNotificationsRead(
        clubId: Int64? = nil,
        tableId: Int64? = nil,
        tournamentId: Int64? = nil
    ) {
        guard isAuthenticated, !session.accessToken.isEmpty else { return }
        let currentSession = session
        Task {
            let res = await api.markNotificationContextRead(
                serverUrl: currentSession.serverUrl,
                token: currentSession.accessToken,
                clubId: clubId,
                tableId: tableId,
                tournamentId: tournamentId
            )
            if case let .success(counts) = res {
                unreadNotificationsCount = counts.unreadCount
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
        case let .openTournament(clubId, tournamentId, openPlayers):
            dismissAutoResumedTableIfSoleRoute()
            if case let .tournamentLobby(existingClubId, _, existingTid, _, _, _) = path.last,
               existingClubId == clubId && existingTid == tournamentId
            {
                tournamentLobbyFocusClubId = clubId
                tournamentLobbyFocusTournamentId = tournamentId
                tournamentLobbyFocusOpenPlayers = openPlayers
                tournamentLobbyFocusNonce += 1
                return
            }
            let cached = notifClubs.first(where: { $0.clubId == clubId })
                ?? sessionStore.savedClubs(serverUrl: session.serverUrl).first(where: { $0.clubId == clubId })
            push(.tournamentLobby(
                clubId: clubId,
                clubName: cached?.name ?? "Club",
                tournamentId: tournamentId,
                isAdminOrManager: cached?.isAdminOrManager == true,
                inviteCode: nil,
                initialOpenPlayers: openPlayers
            ))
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
            let tablesRes = await api.listClubTables(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                clubId: club.clubId
            )
            if case let .success(tables) = tablesRes {
                let tableIds = tables.map(\.tableId).filter { $0 > 0 }
                if !tableIds.isEmpty {
                    let ledgerRoute = AppRoute.combinedLedger(
                        clubId: club.clubId,
                        clubName: club.name,
                        tableIds: tableIds
                    )
                    path = [.clubs, detailRoute, ledgerRoute]
                    pruneStaleTableViewModels()
                    return
                }
            }
            path = [.clubs, detailRoute]
        } else {
            path = [.clubs, detailRoute]
        }
        pruneStaleTableViewModels()
    }
}

struct MainNavigationView: View {
    @ObservedObject var coordinator: AppCoordinator
    @Environment(\.scenePhase) private var scenePhase
    @State private var backgroundKeepaliveTaskId: UIBackgroundTaskIdentifier = .invalid

    var body: some View {
        Group {
            if !coordinator.isAuthenticated {
                AuthScreen(
                    api: coordinator.api,
                    initialServerUrl: coordinator.session.serverUrl,
                    onServerUrlChanged: { normalized in
                        coordinator.updateServerUrl(normalized)
                        coordinator.refreshRemoteConfig(force: true)
                    },
                    onAuthenticated: { authed in
                        coordinator.completeAuthentication(authed)
                    },
                    remoteConfig: coordinator.remoteConfig,
                    pendingLinkContext: coordinator.pendingLinkContext
                )
            } else {
                VStack(spacing: 0) {
                    if let deepLinkErr = coordinator.deepLinkErrorBanner {
                        TopMessageBannerView(
                            message: deepLinkErr,
                            tone: .error,
                            onDismiss: { coordinator.deepLinkErrorBanner = nil }
                        )
                        .frame(maxWidth: 760)
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                        .padding(.bottom, 4)
                    }
                    NavigationStack(path: $coordinator.path) {
                    LobbyScreen(
                        api: coordinator.api,
                        session: coordinator.session,
                        userPrefs: coordinator.userPrefs,
                        recentCodes: coordinator.recentCodes,
                        recentTables: coordinator.recentTables,
                        unreadNotificationsCount: coordinator.unreadNotificationsCount,
                        lobbyNotice: coordinator.lobbyNotice,
                        onDismissLobbyNotice: {
                            coordinator.lobbyNotice = nil
                        },
                        onOpenNotifications: {
                            coordinator.openNotifications()
                        },
                        onProfileUpdated: { nextName, newAvatarId in
                            coordinator.updateProfile(displayName: nextName, avatarId: newAvatarId)
                        },
                        onSaveProfile: { nextName, chosenAvatar in
                            await coordinator.saveProfile(displayName: nextName, avatarId: chosenAvatar)
                        },
                        onCheckDisplayName: { candidate in
                            await coordinator.api.checkDisplayNameAvailability(
                                serverUrl: coordinator.session.serverUrl,
                                token: coordinator.session.accessToken,
                                name: candidate
                            )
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
                        onOpenTournament: { clubId, clubName, tournamentId, inviteCode in
                            coordinator.push(
                                .tournamentLobby(
                                    clubId: clubId,
                                    clubName: clubName,
                                    tournamentId: tournamentId,
                                    isAdminOrManager: false,
                                    inviteCode: inviteCode
                                )
                            )
                        },
                        onOpenBilling: { coordinator.push(.billingRunway) },
                        onOpenGrievance: { coordinator.push(.grievance(initialCategory: "Gameplay")) },
                        onOpenStats: { coordinator.push(.playerStats) },
                        onOpenSavedHands: { coordinator.push(.savedHands) },
                        onOpenHandReplay: { handId in
                            coordinator.push(.handReplay(handId: handId, shareSlug: nil))
                        },
                        remoteConfig: coordinator.remoteConfig,
                        onOpenHandHistory: { idOrCode, tableName in
                            coordinator.push(.tableHands(tableIdOrCode: idOrCode, tableName: tableName))
                        },
                        onOpenTableLedger: { idOrCode, tableName in
                            coordinator.push(.tableLedger(tableIdOrCode: idOrCode, tableName: tableName))
                        },
                        onTableClosed: { tableId in
                            coordinator.cleanupClosedTable(tableId: tableId)
                        },
                        onSwitchServer: { targetUrl in
                            coordinator.performSignOutAndSwitchServer(targetServerUrl: targetUrl)
                        },
                        onSignOut: {
                            coordinator.performSignOutAndSwitchServer(targetServerUrl: nil)
                        },
                        biometricLockEnabled: coordinator.biometricLock.state.isEnabled,
                        biometricLockBusy: coordinator.biometricLock.state.isConfirmingDisable,
                        biometricLockError: coordinator.biometricLock.state.disableErrorMessage,
                        onClearBiometricLockError: {
                            coordinator.biometricLock.clearDisableError()
                        },
                        onToggleBiometricLock: { enabled in
                            coordinator.setBiometricLockEnabled(enabled)
                        },
                        onDeleteAccount: {
                            await coordinator.deleteMyAccount()
                        }
                    )
                    .background(
                        InteractivePopGestureEnabler(delegate: coordinator.popGestureDelegate)
                            .frame(width: 0, height: 0)
                    )
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: AppRoute.self) { route in
                        destinationView(for: route)
                            .background(
                                InteractivePopGestureEnabler(delegate: coordinator.popGestureDelegate)
                                    .frame(width: 0, height: 0)
                            )
                            .toolbar(.hidden, for: .navigationBar)
                    }
                }
                .onChange(of: coordinator.path.count) { oldCount, newCount in
                    if newCount < oldCount {
                        coordinator.pruneStaleTableViewModels()
                    }
                }
                .sheet(item: $coordinator.activeGameInvite) { detail in
                    GameInviteSheetView(
                        detail: detail,
                        api: coordinator.api,
                        session: coordinator.session,
                        onOpenClub: { clubId, clubName in
                            coordinator.activeGameInvite = nil
                            coordinator.push(
                                .clubDetail(
                                    clubId: clubId,
                                    clubName: clubName,
                                    role: "Member",
                                    status: "Active",
                                    nickname: coordinator.session.displayName.isEmpty ? "Player" : coordinator.session.displayName,
                                    initialOpenMembers: false
                                )
                            )
                        },
                        onDismiss: { coordinator.activeGameInvite = nil }
                    )
                    .presentationDetents([.medium])
                    .pokerSheetChrome()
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
                                tableId: item.tableId,
                                tournamentId: item.tournamentId
                            )
                            coordinator.handleNotificationDeepLink(target)
                        },
                        onDismiss: { coordinator.showNotificationsSheet = false }
                    )
                }
                .onChange(of: coordinator.path) { _, _ in
                    coordinator.pruneStaleTableViewModels()
                }
                .onChange(of: coordinator.pendingNotificationTarget) { _, target in
                    guard let target,
                          coordinator.isAuthenticated,
                          !coordinator.biometricLock.state.isBlocking
                    else { return }
                    coordinator.pendingNotificationTarget = nil
                    coordinator.handleNotificationDeepLink(target)
                }
                .onAppear {
                    if let target = coordinator.pendingNotificationTarget,
                       coordinator.isAuthenticated,
                       !coordinator.biometricLock.state.isBlocking
                    {
                        coordinator.pendingNotificationTarget = nil
                        coordinator.handleNotificationDeepLink(target)
                    }
                }
                    if let banner = coordinator.visibleSeatedBanner {
                        ReturnToTableBannerView(
                            banner: banner,
                            onReturn: { coordinator.returnToSeatedTable() },
                            onDismiss: {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    coordinator.dismissSeatedBanner()
                                }
                            }
                        )
                        .frame(maxWidth: 640)
                        .padding(.horizontal, 12)
                        .padding(.top, 4)
                        .padding(.bottom, 6)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .tint(PokerColors.gold)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .overlay {
            let isInActiveTable: Bool = {
                if case .table = coordinator.path.last { return true }
                return false
            }()
            let currentBuild = Int((Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1") ?? 1
            let rawGate = coordinator.remoteConfig.evaluateAppGate(currentBuild: currentBuild, isInActiveTable: isInActiveTable)
            let visibleGate: AppGateState = {
                if case let .softUpdate(recommended, _, _) = rawGate,
                   (coordinator.remoteConfigStore.isSoftUpdateDismissed(recommended) || coordinator.dismissedSoftUpdateBuild >= recommended)
                {
                    return .none
                }
                return rawGate
            }()
            RemoteConfigGateOverlayView(
                gate: visibleGate,
                onDismissSoftUpdate: { build in
                    coordinator.dismissSoftUpdate(recommendedBuild: build)
                }
            )
        }
        .onChange(of: coordinator.biometricLock.state.isBlocking) { wasBlocking, isBlocking in
            if wasBlocking && !isBlocking && coordinator.isAuthenticated {
                coordinator.handleUnlocked()
            }
        }
        .onChange(of: scenePhase, initial: true) { _, newPhase in
            if newPhase == .active {
                if backgroundKeepaliveTaskId != .invalid {
                    UIApplication.shared.endBackgroundTask(backgroundKeepaliveTaskId)
                    backgroundKeepaliveTaskId = .invalid
                }
                coordinator.biometricLock.onAppForegrounded()
                if !coordinator.biometricLock.state.isBlocking {
                    coordinator.handleAppBecameActive()
                    coordinator.refreshSeatedTableFromServer()
                    coordinator.refreshRemoteConfig(force: false)
                }
            } else if newPhase == .background {
                coordinator.biometricLock.onAppBackgrounded()
                if backgroundKeepaliveTaskId == .invalid {
                    backgroundKeepaliveTaskId = UIApplication.shared.beginBackgroundTask(withName: "PokerKeepalive") {
                        if backgroundKeepaliveTaskId != .invalid {
                            UIApplication.shared.endBackgroundTask(backgroundKeepaliveTaskId)
                            backgroundKeepaliveTaskId = .invalid
                        }
                    }
                }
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
                remoteConfig: coordinator.remoteConfig,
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
                onBack: { coordinator.pop() }
            )

        case let .clubDetail(clubId, clubName, role, status, nickname, initialOpenMembers):
            ClubDetailScreen(
                api: coordinator.api,
                session: coordinator.session,
                userPrefs: coordinator.userPrefs,
                remoteConfig: coordinator.remoteConfig,
                club: ClubSummary(
                    clubId: clubId,
                    name: clubName,
                    role: role,
                    nickname: nickname,
                    status: status
                ),
                initialOpenMembers: initialOpenMembers,
                clubBookEnabled: coordinator.remoteConfig.clubBook.enabled,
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
                onOpenCombinedLedger: { cid, cname, tableIds in
                    coordinator.push(.combinedLedger(clubId: cid, clubName: cname, tableIds: tableIds))
                },
                onOpenTournamentLobby: { tid in
                    let isDir = role.caseInsensitiveCompare("owner") == .orderedSame || role.caseInsensitiveCompare("manager") == .orderedSame
                    coordinator.push(
                        .tournamentLobby(
                            clubId: clubId,
                            clubName: clubName,
                            tournamentId: tid,
                            isAdminOrManager: isDir
                        )
                    )
                },
                onClubDeleted: { coordinator.pop() },
                onBack: { coordinator.pop() }
            )

        case let .tournamentLobby(clubId, clubName, tournamentId, isAdminOrManager, inviteCode, initialOpenPlayers):
            let isFocusedLobby = coordinator.tournamentLobbyFocusClubId == clubId &&
                coordinator.tournamentLobbyFocusTournamentId == tournamentId
            TournamentLobbyScreen(
                api: coordinator.api,
                session: coordinator.session,
                clubId: clubId,
                clubName: clubName,
                tournamentId: tournamentId,
                isAdminOrManager: isAdminOrManager,
                inviteCode: inviteCode,
                initialOpenPlayers: initialOpenPlayers,
                externalRefreshNonce: isFocusedLobby ? coordinator.tournamentLobbyFocusNonce : 0,
                externalOpenPlayers: isFocusedLobby && coordinator.tournamentLobbyFocusOpenPlayers,
                onOpenTable: { tableId, tableName in
                    coordinator.openTable(
                        idOrCode: String(tableId),
                        roomCode: nil,
                        tableName: tableName,
                        numericTableId: tableId
                    )
                },
                onOpenHandHistory: { idOrCode, tableName in
                    coordinator.push(.tableHands(tableIdOrCode: idOrCode, tableName: tableName))
                },
                onBack: { coordinator.pop() }
            )

        case let .combinedLedger(clubId, clubName, tableIds):
            ClubLedgerScreen(
                api: coordinator.api,
                session: coordinator.session,
                clubId: clubId,
                clubName: clubName,
                tableIds: tableIds,
                clubBookEnabled: coordinator.remoteConfig.clubBook.enabled,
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
                onCheckDisplayName: { candidate in
                    await coordinator.api.checkDisplayNameAvailability(
                        serverUrl: coordinator.session.serverUrl,
                        token: coordinator.session.accessToken,
                        name: candidate
                    )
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
                onOpenBilling: {
                    coordinator.push(.billingRunway)
                },
                onOpenStats: {
                    coordinator.push(.playerStats)
                },
                onTableEndedNotice: { msg in
                    coordinator.lobbyNotice = msg
                },
                remoteConfig: coordinator.remoteConfig,
                onOpenTournamentLobby: { cid, cName, tid, isDirector in
                    coordinator.push(
                        .tournamentLobby(
                            clubId: cid,
                            clubName: cName,
                            tournamentId: tid,
                            isAdminOrManager: isDirector
                        )
                    )
                },
                isBiometricLocked: coordinator.biometricLock.state.isBlocking,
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
                clubBookEnabled: coordinator.remoteConfig.clubBook.enabled,
                onOpenHandHistory: { idOrCode, tName in
                    coordinator.push(.tableHands(tableIdOrCode: idOrCode, tableName: tName))
                },
                onOpenTable: { idOrCode, tName in
                    coordinator.openTable(idOrCode: idOrCode, roomCode: nil, tableName: tName)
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
                onBack: { coordinator.pop() },
                remoteConfig: coordinator.remoteConfig
            )

        case let .grievance(initialCategory):
            GrievanceScreen(
                api: coordinator.api,
                session: coordinator.session,
                initialCategory: initialCategory,
                onBack: { coordinator.pop() },
                remoteConfig: coordinator.remoteConfig
            )

        case .playerStats:
            PlayerStatsScreen(
                api: coordinator.api,
                session: coordinator.session,
                remoteConfig: coordinator.remoteConfig,
                onOpenBilling: { coordinator.push(.billingRunway) },
                onBack: { coordinator.pop() }
            )

        case .savedHands:
            SavedHandsScreen(
                api: coordinator.api,
                session: coordinator.session,
                onOpenReplay: { handId in
                    coordinator.push(.handReplay(handId: handId, shareSlug: nil))
                },
                onBack: { coordinator.pop() }
            )
        }
    }
}

struct SeatedTableBannerState: Equatable {
    let instanceId: String?
    let tableIdOrCode: String
    let roomCode: String?
    let tableName: String
    let numericTableId: Int64?
    let isHeroTurn: Bool
    let turnRemainingSecs: Int?
}

private struct ReturnToTableBannerView: View {
    let banner: SeatedTableBannerState
    let onReturn: () -> Void
    let onDismiss: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onReturn) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(banner.isHeroTurn ? PokerColors.gold.opacity(0.24) : PokerColors.feltCenter)
                            .frame(width: 32, height: 32)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        banner.isHeroTurn ? PokerColors.borderGold : PokerColors.borderEmerald,
                                        lineWidth: 1
                                    )
                            )
                        Image(systemName: banner.isHeroTurn ? "bolt.fill" : "suit.spade.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(banner.isHeroTurn ? PokerColors.goldBright : PokerColors.signalGood)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(banner.isHeroTurn ? "Your Turn to Act" : "Seated at Table")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(banner.isHeroTurn ? PokerColors.goldBright : PokerColors.textPrimary)
                            if let remainingSecs = banner.turnRemainingSecs {
                                Text("\(remainingSecs)s")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced).monospacedDigit())
                                    .foregroundColor(PokerColors.onGold)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(PokerColors.gold, in: Capsule())
                            }
                        }
                        Text(banner.tableName)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(PokerColors.textMuted)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    HStack(spacing: 4) {
                        Text(banner.isHeroTurn ? "Act Now" : "Return")
                            .font(.system(size: 12.5, weight: .bold))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundColor(banner.isHeroTurn ? PokerColors.onGold : PokerColors.gold)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(banner.isHeroTurn ? PokerColors.gold : PokerColors.gold.opacity(0.14))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(PokerColors.gold.opacity(banner.isHeroTurn ? 0 : 0.45), lineWidth: 1)
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(PokerColors.textMuted)
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.08), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, onDismiss == nil ? 12 : 4)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [PokerColors.cardGradientTop, PokerColors.cardGradientBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: Color.black.opacity(0.45), radius: 10, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    banner.isHeroTurn ? PokerColors.borderGold : PokerColors.borderEmerald,
                    lineWidth: banner.isHeroTurn ? 1.5 : 1
                )
        )
        .onChange(of: banner.isHeroTurn) { _, isTurn in
            if isTurn {
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
            }
        }
    }
}

private struct GameInviteSheetView: View {
    @State var detail: ScheduleInviteDetailResponse
    let api: PokerApiClient
    let session: UserSession
    let onOpenClub: (Int64, String) -> Void
    let onDismiss: () -> Void

    @State private var busy = false
    @State private var notice: String?

    var body: some View {
        let sched = detail.schedule
        let startDate = Date(timeIntervalSince1970: Double(sched.scheduledStartMs) / 1000.0)
        let formattedTime = startDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
        let admissionNote: String = {
            switch detail.clubMembershipStatus {
            case "Active":
                return "You are an active member of this club."
            case "Pending":
                return "Your club join request is pending admin approval."
            default:
                return detail.autoApproveJoinRequests
                    ? "RSVPing In or Maybe will automatically add you to \(detail.clubName)."
                    : "This club requires approval. RSVPing In or Maybe queues your join request for the host."
            }
        }()

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("UPCOMING CLUB GAME")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PokerColors.gold)
                        .tracking(0.8)
                    Text(sched.title)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(PokerColors.textPrimary)
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(PokerColors.textMuted)
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.08), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            PokerHairlineDivider()

            VStack(alignment: .leading, spacing: 4) {
                Text("\(detail.clubName) • \(sched.variant) \(sched.smallBlind)/\(sched.bigBlind) • \(sched.maxSeats)-Max")
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                    .foregroundColor(PokerColors.textPrimary)
                Text("\(formattedTime) • \(sched.inCount)/\(sched.maxSeats) In · \(sched.maybeCount) Maybe")
                    .font(.system(size: 13).monospacedDigit())
                    .foregroundColor(PokerColors.goldBright)
            }

            Text(admissionNote)
                .font(.system(size: 13))
                .foregroundColor(PokerColors.textMuted)

            if let notice {
                Text(notice)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(PokerColors.signalGood)
            }

            HStack(spacing: 10) {
                ForEach([("in", "I'm In"), ("maybe", "Maybe"), ("out", "Out")], id: \.0) { status, label in
                    let isSelected = sched.viewerRsvp?.lowercased() == status
                    Button {
                        submitRsvp(status: status, label: label)
                    } label: {
                        Text(label)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(isSelected ? PokerColors.goldBright : PokerColors.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .background(
                                isSelected ? PokerColors.gold.opacity(0.16) : PokerColors.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? PokerColors.borderGold : PokerColors.borderSubtle,
                                        lineWidth: 1
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(busy || (sched.inviteCode ?? "").isEmpty)
                }
            }

            if detail.clubMembershipStatus == "Active" {
                PokerPrimaryButton("Open \(detail.clubName)") {
                    onOpenClub(detail.clubId, detail.clubName)
                }
            }

            Text("18+ • Virtual Play Chips Only • No Cash Value")
                .font(.system(size: 11))
                .foregroundColor(PokerColors.textMuted)
                .frame(maxWidth: .infinity, alignment: .center)
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(PokerColors.sheetBg.ignoresSafeArea())
    }

    private func submitRsvp(status: String, label: String) {
        guard let code = detail.schedule.inviteCode, !code.isEmpty else { return }
        busy = true
        notice = nil
        Task {
            let res = await api.rsvpScheduleByInvite(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                inviteCode: code,
                status: status
            )
            busy = false
            switch res {
            case let .success(resp):
                detail = ScheduleInviteDetailResponse(
                    schedule: resp.schedule,
                    clubId: resp.clubId,
                    clubName: resp.clubName,
                    clubMembershipStatus: resp.clubMembershipStatus,
                    autoApproveJoinRequests: detail.autoApproveJoinRequests,
                    inviteUrl: resp.inviteUrl
                )
                if resp.joinedClub {
                    notice = "RSVP saved & you joined \(resp.clubName)!"
                } else if resp.clubJoinPending {
                    notice = "RSVP saved — join request sent to \(resp.clubName)!"
                } else {
                    notice = "RSVP saved: \(label)"
                }
            case let .failure(err):
                notice = err.userFriendlyMessage(fallback: "Failed to update RSVP.")
            }
        }
    }
}

@MainActor
final class NavigationPopGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var navigationController: UINavigationController?
    private let currentTopRoute: () -> AppRoute?

    init(currentTopRoute: @escaping () -> AppRoute?) {
        self.currentTopRoute = currentTopRoute
    }

    func attach(to navController: UINavigationController?) {
        guard let nav = navController ?? navigationController else { return }
        navigationController = nav
        if let pop = nav.interactivePopGestureRecognizer {
            if pop.delegate !== self {
                pop.delegate = self
            }
            if !pop.isEnabled {
                pop.isEnabled = true
            }
        }
        if #available(iOS 26.0, *), let contentPop = nav.interactiveContentPopGestureRecognizer {
            if contentPop.delegate !== self {
                contentPop.delegate = self
            }
            if !contentPop.isEnabled {
                contentPop.isEnabled = true
            }
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let nav = navigationController,
              nav.viewControllers.count > 1,
              nav.transitionCoordinator == nil,
              let top = currentTopRoute()
        else {
            return false
        }
        if case .table = top {
            return false
        }
        if #available(iOS 26.0, *), gestureRecognizer === nav.interactiveContentPopGestureRecognizer {
            if case .clubDetail = top {
                return false
            }
            return true
        }
        return true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        guard let pop = navigationController?.interactivePopGestureRecognizer else { return false }
        return gestureRecognizer === pop && otherGestureRecognizer is UIPanGestureRecognizer
    }
}

private struct InteractivePopGestureEnabler: UIViewControllerRepresentable {
    let delegate: NavigationPopGestureDelegate

    func makeUIViewController(context: Context) -> PopGestureAnchorViewController {
        let vc = PopGestureAnchorViewController()
        vc.popDelegate = delegate
        return vc
    }

    func updateUIViewController(_ uiViewController: PopGestureAnchorViewController, context: Context) {
        uiViewController.popDelegate = delegate
        uiViewController.attachIfPossible()
        DispatchQueue.main.async { [weak uiViewController] in
            uiViewController?.attachIfPossible()
        }
    }

    final class PopGestureAnchorViewController: UIViewController {
        weak var popDelegate: NavigationPopGestureDelegate?

        private func findNavigationController() -> UINavigationController? {
            if let nav = navigationController { return nav }
            var cursorParent = parent
            while let p = cursorParent {
                if let nav = p as? UINavigationController { return nav }
                if let nav = p.navigationController { return nav }
                cursorParent = p.parent
            }
            var responder: UIResponder? = view.next
            while let r = responder {
                if let nav = r as? UINavigationController { return nav }
                if let vc = r as? UIViewController, let nav = vc.navigationController { return nav }
                responder = r.next
            }
            return nil
        }

        func attachIfPossible() {
            popDelegate?.attach(to: findNavigationController())
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            attachIfPossible()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            attachIfPossible()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            attachIfPossible()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            attachIfPossible()
        }
    }
}
