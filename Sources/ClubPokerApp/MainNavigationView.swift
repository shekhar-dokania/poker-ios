import ClubPokerCore
import Combine
import SwiftUI

enum AppRoute: Hashable, Sendable {
    case clubs
    case clubDetail(clubId: Int64, clubName: String, role: String, status: String, nickname: String)
    case clubLedger(clubId: Int64, clubName: String)
    case table(tableIdOrCode: String, roomCode: String?, tableName: String?, numericTableId: Int64?, instanceId: String)
    case tableHands(tableIdOrCode: String, tableName: String)
    case tableLedger(tableIdOrCode: String, tableName: String)
    case handReplay(handId: Int64)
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

    private var tableViewModels: [String: TableViewModel] = [:]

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
        guard let code = extractClubInviteCode(url.absoluteString), !code.isEmpty else { return }
        pendingInviteCode = code
        if isAuthenticated && path.last != .clubs {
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
        if let pending = pendingInviteCode, !pending.isEmpty {
            path.append(.clubs)
        }
        startBillingRecoveryIfAuthenticated()
    }

    func updateAvatarId(_ avatarId: String?) {
        sessionStore.saveAvatarId(avatarId)
        session.avatarId = avatarId
    }

    func saveAvatar(_ chosen: String?) async -> Result<String?, Error> {
        let res = await api.updateMyAvatar(baseUrl: session.serverUrl, authJwt: session.accessToken, avatarId: chosen)
        if case let .success(saved) = res {
            updateAvatarId(saved)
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
    }

    func handleSessionInvalidated() {
        for vm in tableViewModels.values {
            vm.cleanup()
        }
        tableViewModels.removeAll()
        path.removeAll()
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
        path.removeAll()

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
            onResolvedTableInfo: { [weak self] resolvedId, resolvedName in
                guard let self else { return }
                self.sessionStore.addRecentTableId(
                    tableIdOrCode,
                    label: resolvedName,
                    tableId: resolvedId,
                    serverUrl: self.session.serverUrl
                )
                self.recentTables = self.sessionStore.recentTableIds(serverUrl: self.session.serverUrl)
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
    }

    func handleAppBecameActive() {
        guard isAuthenticated else { return }
        for vm in tableViewModels.values {
            vm.handleForegroundResume()
        }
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
                        onAvatarUpdated: { newAvatarId in
                            coordinator.updateAvatarId(newAvatarId)
                        },
                        onSaveAvatar: { chosen in
                            await coordinator.saveAvatar(chosen)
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
                        }
                    )
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: AppRoute.self) { route in
                        destinationView(for: route)
                            .toolbar(.hidden, for: .navigationBar)
                    }
                }
                .onChange(of: coordinator.path) { _, _ in
                    coordinator.pruneStaleTableViewModels()
                }
            }
        }
        .background(PokerColors.deepBg.ignoresSafeArea())
        .tint(PokerColors.gold)
        .onChange(of: scenePhase) { _, newPhase in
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
                onConsumeInviteCode: { coordinator.consumeInviteCode() },
                onSelectClub: { club in
                    coordinator.push(
                        .clubDetail(
                            clubId: club.clubId,
                            clubName: club.name,
                            role: club.role,
                            status: club.status,
                            nickname: club.nickname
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

        case let .clubDetail(clubId, clubName, role, status, nickname):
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
                onSaveAvatar: { chosen in
                    await coordinator.saveAvatar(chosen)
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
                    coordinator.push(.handReplay(handId: handId))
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

        case let .handReplay(handId):
            HandReplayScreen(
                api: coordinator.api,
                session: coordinator.session,
                handId: handId,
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
