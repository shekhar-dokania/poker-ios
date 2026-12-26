import Combine
import Foundation

@MainActor
public final class TableViewModel: ObservableObject {
    @Published public private(set) var uiState: TableUiState
    @Published public private(set) var blockedUserIds: Set<Int64> = []
    @Published public private(set) var storeProducts: [String: StoreProductInfo] = [:]
    public let actionEffectEvents = PassthroughSubject<(seat: Int, kind: ActionKind, amount: Int64), Never>()

    private let api: PokerApiClient
    private let session: UserSession
    private let storeBilling: (any StoreBillingPort)?
    private let ws = PokerWebSocketClient()
    private let onResolvedTableInfo: (_ numericTableId: Int64, _ tableName: String, _ roomCode: String?) -> Void
    private let onTableUnavailable: () -> Void
    private let onTournamentTableMoved: (_ move: TournamentTableMovedPayload, _ tournamentId: Int64, _ tournamentName: String?, _ clubId: Int64?) -> Void

    private var cancellables: Set<AnyCancellable> = []
    private let refillIdempotencyTracker = TopUpIdempotencyTracker()
    private let seedCeremonyResponder = SeedCeremonyResponder()

    private nonisolated(unsafe) var timerTask: Task<Void, Never>?
    private nonisolated(unsafe) var noticeTask: Task<Void, Never>?
    private nonisolated(unsafe) var announcementTask: Task<Void, Never>?
    private nonisolated(unsafe) var pendingActionTimeoutTask: Task<Void, Never>?
    private nonisolated(unsafe) var metadataTask: Task<Void, Never>?
    private nonisolated(unsafe) var hudTask: Task<Void, Never>?
    private nonisolated(unsafe) var chatPreviewTask: Task<Void, Never>?
    private nonisolated(unsafe) var reactionTasks: [Int: Task<Void, Never>] = [:]
    private var statsEnabled: Bool = false
    private var lastHudHandId: UInt64 = 0
    private var lastHudTableId: Int64? = nil
    private var lastHudSeatSignature: String = ""
    private var awaitingReconnectSync = false

    public init(
        api: PokerApiClient,
        session: UserSession,
        tableIdOrCode: String,
        roomCode: String?,
        initialTableName: String? = nil,
        initialNumericTableId: Int64? = nil,
        autoConnect: Bool = true,
        storeBilling: (any StoreBillingPort)? = nil,
        onResolvedTableInfo: @escaping (_ numericTableId: Int64, _ tableName: String, _ roomCode: String?) -> Void = { _, _, _ in },
        onTableUnavailable: @escaping () -> Void = {},
        onTournamentTableMoved: @escaping (_ move: TournamentTableMovedPayload, _ tournamentId: Int64, _ tournamentName: String?, _ clubId: Int64?) -> Void = { _, _, _, _ in }
    ) {
        self.api = api
        self.session = session
        self.storeBilling = storeBilling
        self.storeProducts = storeBilling?.storeProducts ?? [:]
        self.onResolvedTableInfo = onResolvedTableInfo
        self.onTableUnavailable = onTableUnavailable
        self.onTournamentTableMoved = onTournamentTableMoved

        let trimmedName = initialTableName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let resolvedName = trimmedName.isEmpty ? "Private Table" : trimmedName
        let parsedId = initialNumericTableId ?? Int64(tableIdOrCode.trimmingCharacters(in: .whitespacesAndNewlines))

        self.uiState = TableUiState(
            serverUrl: session.serverUrl,
            tableIdOrCode: tableIdOrCode,
            numericTableId: parsedId,
            roomCode: roomCode,
            tableName: resolvedName,
            heroUserId: session.userId
        )

        bindWebSocket()
        startCountdownTicker()

        if autoConnect {
            loadTableMetadata()
            ws.connect(
                baseUrl: session.serverUrl,
                tableIdOrCode: tableIdOrCode,
                authJwt: session.accessToken,
                tokenProvider: makeWebSocketTokenProvider()
            )
        }
    }

    public func applyRemoteConfig(_ config: RemoteConfig) {
        ws.applyRemoteConfig(config)
        let nextEnabled = config.stats.enabled
        let changed = nextEnabled != statsEnabled
        statsEnabled = nextEnabled
        if !nextEnabled {
            hudTask?.cancel()
            hudTask = nil
            uiState.tableHud = nil
            lastHudTableId = nil
            lastHudHandId = 0
            lastHudSeatSignature = ""
        } else if changed || (uiState.tableHud == nil && uiState.numericTableId != nil) {
            refreshTableHud()
        }
    }

    private func makeWebSocketTokenProvider() -> (@Sendable (_ failedJwt: String?) async -> String?)? {
        guard let coordinator = api.sessionCoordinator else { return nil }
        let serverUrl = session.serverUrl
        return { failedJwt in
            if let failedJwt, !failedJwt.isEmpty {
                if let refreshed = try? await coordinator.refreshAfter401(baseUrl: serverUrl, failedAccessToken: failedJwt) {
                    return refreshed.accessToken
                }
                return await coordinator.currentAccessToken(for: serverUrl)
            }
            return await coordinator.refreshIfNeeded(baseUrl: serverUrl)
        }
    }

    deinit {
        timerTask?.cancel()
        noticeTask?.cancel()
        announcementTask?.cancel()
        pendingActionTimeoutTask?.cancel()
        metadataTask?.cancel()
        hudTask?.cancel()
        chatPreviewTask?.cancel()
        for task in reactionTasks.values {
            task.cancel()
        }
    }

    private func bindWebSocket() {
        ws.$connectionState
            .sink { [weak self] conn in
                guard let self else { return }
                if conn != .connected {
                    self.awaitingReconnectSync = true
                    self.pendingActionTimeoutTask?.cancel()
                    self.pendingActionTimeoutTask = nil
                    self.uiState.pendingActionMsgId = nil
                }
                let wasConnected = self.uiState.connectionState == .connected
                self.uiState.connectionState = conn
                if conn == .connected && !wasConnected && self.statsEnabled && self.uiState.numericTableId != nil {
                    self.refreshTableHud()
                }
            }
            .store(in: &cancellables)

        ws.$disconnectKind
            .sink { [weak self] kind in
                self?.uiState.disconnectKind = kind
            }
            .store(in: &cancellables)

        ws.$rttMs
            .sink { [weak self] rtt in
                self?.uiState.rttMs = rtt
            }
            .store(in: &cancellables)

        ws.$networkQuality
            .sink { [weak self] quality in
                self?.uiState.networkQualityOverride = quality
            }
            .store(in: &cancellables)

        ws.$tableNotFound
            .filter { $0 }
            .sink { [weak self] _ in
                guard let self else { return }
                self.uiState.tableNotFound = true
                self.uiState.tableLoadError = self.uiState.isQuickSeat
                    ? "This Quick Seat table has ended."
                    : "This table has ended."
                self.ws.disconnect()
                self.onTableUnavailable()
            }
            .store(in: &cancellables)

        ws.envelopesPublisher
            .sink { [weak self] env in
                self?.handleServerEnvelope(env)
            }
            .store(in: &cancellables)

        ws.tournamentEventsPublisher
            .sink { [weak self] tEnv in
                self?.handleTournamentWsEnvelope(tEnv)
            }
            .store(in: &cancellables)
    }

    private func handleTournamentWsEnvelope(_ env: TournamentWsEnvelope) {
        uiState.isTournamentMode = true
        if uiState.tournamentId == nil {
            uiState.tournamentId = env.tournamentId
        }
        switch env.event {
        case let .hudUpdate(hud):
            uiState.tournamentHud = hud
            if hud.smallBlind > 0 { uiState.smallBlind = hud.smallBlind }
            if hud.bigBlind > 0 { uiState.bigBlind = hud.bigBlind }
            uiState.ante = hud.ante
            if hud.status == .onBreak || hud.isBreak {
                if uiState.tournamentBreak == nil {
                    uiState.tournamentBreak = TournamentBreakState(
                        durationSecs: max(1, (hud.levelRemainingMs + 999) / 1000),
                        remainingMs: hud.levelRemainingMs,
                        manual: false,
                        message: "Tournament Break"
                    )
                } else {
                    uiState.tournamentBreak?.remainingMs = hud.levelRemainingMs
                }
            } else if uiState.tournamentBreak != nil && hud.status == .running {
                uiState.tournamentBreak = nil
            }
        case let .tableMoved(move):
            if move.userId == session.userId {
                onTournamentTableMoved(move, env.tournamentId, uiState.tournamentName, uiState.clubId)
            }
            refreshTournamentLobby()
        case let .breakStarted(brk):
            uiState.tournamentBreak = TournamentBreakState(
                durationSecs: brk.durationSecs,
                remainingMs: brk.remainingMs,
                manual: brk.manual,
                message: brk.message
            )
            refreshTournamentLobby()
        case let .breakEnded(ended):
            uiState.tournamentBreak = nil
            if ended.smallBlind > 0 { uiState.smallBlind = ended.smallBlind }
            if ended.bigBlind > 0 { uiState.bigBlind = ended.bigBlind }
            uiState.ante = ended.ante
            showTransientNotice("Break ended • Level \(ended.currentLevel) (\(ended.smallBlind)/\(ended.bigBlind))")
            refreshTournamentLobby()
        case let .announcement(ann):
            uiState.tournamentAnnouncement = ann
            announcementTask?.cancel()
            announcementTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard !Task.isCancelled, let self else { return }
                if self.uiState.tournamentAnnouncement == ann {
                    self.uiState.tournamentAnnouncement = nil
                }
            }
        case let .eliminated(elim):
            if elim.userId == session.userId {
                uiState.tournamentElimination = elim
                uiState.showTournamentEndSheet = true
            } else if elim.bountyHeadAddedChips > 0 || elim.bountyLockedChips > 0 {
                let rankSuffix = elim.finishRank.map { " (#\($0))" } ?? ""
                showTransientNotice("\(elim.displayName) eliminated\(rankSuffix)")
            }
            refreshTournamentLobby()
        case let .finished(fin):
            uiState.tournamentBreak = nil
            uiState.tournamentFinished = fin
            uiState.showTournamentEndSheet = true
            fetchTournamentResults()
            refreshTournamentLobby()
        }
    }

    private func handleServerEnvelope(_ env: ServerEnvelope) {
        if case let .seedCeremony(ceremonyEvent) = env.payload {
            let response = seedCeremonyResponder.onEvent(ceremonyEvent)
            switch response {
            case let .commit(handId, clientCommit):
                ws.sendSeedCommit(handId: handId, clientCommit: clientCommit)
            case let .reveal(handId, clientSecret):
                ws.sendSeedReveal(handId: handId, clientSecret: clientSecret)
            case nil:
                break
            }
            uiState = TableStateReducer.recordSeedCeremony(uiState, event: ceremonyEvent, response: response)
            return
        }
        let prevBanner = uiState.noticeBanner
        let prevNumericId = uiState.numericTableId
        let prevPreviewId = uiState.latestChatPreview?.id
        uiState = TableStateReducer.reduce(uiState, env)
        let after = uiState

        if let resolvedId = after.numericTableId, prevNumericId == nil {
            onResolvedTableInfo(resolvedId, after.tableName, after.roomCode)
            if statsEnabled {
                refreshTableHud()
            }
        }
        if statsEnabled, let tid = after.numericTableId, tid > 0 {
            let seatSig = after.seats
                .filter { $0.userId > 0 && $0.status != .empty }
                .sorted { $0.seat < $1.seat }
                .map { "\($0.seat):\($0.userId)" }
                .joined(separator: ",")
            let handChanged = after.handId > 0 && after.handId != lastHudHandId
            let seatsChanged = !seatSig.isEmpty && seatSig != lastHudSeatSignature
            if handChanged || seatsChanged || lastHudTableId != tid {
                refreshTableHud(handIdOverride: after.handId, seatSignature: seatSig)
            }
        }
        if after.tableTerminated {
            ws.disconnect()
            onTableUnavailable()
        }
        if case let .notice(notice) = env.payload,
           case let .moderation(message) = notice,
           message.localizedCaseInsensitiveContains("co-host")
        {
            loadTableMetadata()
        }
        if after.pendingActionMsgId == nil {
            pendingActionTimeoutTask?.cancel()
            pendingActionTimeoutTask = nil
        }

        if let nextBanner = after.noticeBanner, nextBanner != prevBanner {
            noticeTask?.cancel()
            noticeTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard !Task.isCancelled, let self else { return }
                if self.uiState.noticeBanner == nextBanner {
                    self.uiState.noticeBanner = nil
                }
            }
        }

        let isSnapshot: Bool
        let isSnapshotOrDelta: Bool
        switch env.payload {
        case .snapshot:
            isSnapshot = true
            isSnapshotOrDelta = true
        case .delta:
            isSnapshot = false
            isSnapshotOrDelta = true
        default:
            isSnapshot = false
            isSnapshotOrDelta = false
        }
        if after.tableTerminated || after.takenOverByOtherDevice {
            uiState.queuedOfflineAction = nil
            awaitingReconnectSync = false
        } else if isSnapshotOrDelta,
                  after.connectionState == .connected,
                  let queued = uiState.queuedOfflineAction,
                  awaitingReconnectSync || isSnapshot
        {
            awaitingReconnectSync = false
            uiState.queuedOfflineAction = nil
            switch evaluateQueuedOfflineAction(queued, state: after) {
            case .send:
                if let msgId = ws.sendPlayerAction(
                    handId: queued.handId,
                    turnToken: queued.turnToken,
                    kind: queued.kind,
                    amount: queued.amount
                ) {
                    uiState.pendingActionMsgId = msgId
                    startPendingActionTimeout(msgId: msgId)
                    showTransientNotice("Reconnected — sent \(queued.label)")
                } else {
                    uiState.queuedOfflineAction = queued
                    awaitingReconnectSync = true
                }
            case let .discard(reason):
                showTransientNotice(reason)
            }
        }

        if case let .delta(delta) = env.payload, case let .action(actionEv) = delta.kind {
            let actSeat = actionEv.seat
            actionEffectEvents.send((seat: actSeat, kind: actionEv.actionKind, amount: actionEv.amount))
            if let badgeSeq = uiState.seatActionBadges[actSeat]?.seq {
                Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 2_600_000_000)
                    guard !Task.isCancelled, let self else { return }
                    if let cur = self.uiState.seatActionBadges[actSeat], cur.seq == badgeSeq {
                        self.uiState.seatActionBadges.removeValue(forKey: actSeat)
                    }
                }
            }
        }

        if case let .delta(delta) = env.payload,
           case let .chat(chatEv) = delta.kind,
           chatEv.content != nil
        {
            let seat = chatEv.senderSeat
            reactionTasks.removeValue(forKey: seat)?.cancel()
            reactionTasks[seat] = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard !Task.isCancelled, let self else { return }
                self.uiState.seatReactions.removeValue(forKey: seat)
                self.reactionTasks.removeValue(forKey: seat)
            }
        }

        if let nextPreview = after.latestChatPreview, nextPreview.id != prevPreviewId {
            chatPreviewTask?.cancel()
            chatPreviewTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                guard !Task.isCancelled, let self else { return }
                if self.uiState.latestChatPreview?.id == nextPreview.id {
                    self.uiState.latestChatPreview = nil
                }
            }
        }
    }

    public func refreshTableMetadata() {
        loadTableMetadata()
    }

    private func loadTableMetadata() {
        let idOrCode = uiState.tableIdOrCode
        metadataTask?.cancel()
        metadataTask = Task { [weak self] in
            guard let self else { return }
            let res = await self.api.getTableView(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                tableIdOrCode: idOrCode
            )
            guard !Task.isCancelled else { return }
            switch res {
            case let .success(detail):
                let cleanName = detail.tableName.trimmingCharacters(in: .whitespacesAndNewlines)
                let resolvedName = cleanName.isEmpty ? self.uiState.tableName : detail.tableName
                self.uiState.numericTableId = detail.tableId
                self.uiState.ownerId = detail.ownerId
                self.uiState.clubId = detail.clubId
                self.uiState.canTerminate = detail.canTerminate
                self.uiState.serverCanManageFloor = detail.canManageFloor
                self.uiState.serverCanManageCoHosts = detail.canManageCoHosts
                self.uiState.coHostUserIds = Set(detail.coHostUserIds)
                self.uiState.launchedByUserId = detail.launchedByUserId > 0 ? detail.launchedByUserId : nil
                if let hostName = detail.launchedByName?.trimmingCharacters(in: .whitespacesAndNewlines), !hostName.isEmpty {
                    self.uiState.launchedByName = hostName
                } else {
                    self.uiState.launchedByName = nil
                }
                self.uiState.clubManagerUserIds = Set(detail.clubManagerUserIds)
                self.uiState.isQuickSeat = detail.isQuickSeat
                self.uiState.minBuyin = max(1, detail.minBuyin)
                self.uiState.maxBuyin = max(max(1, detail.minBuyin), detail.maxBuyin)
                if let rc = detail.roomCode {
                    self.uiState.roomCode = rc
                }
                self.uiState.tableName = resolvedName
                self.uiState.smallBlind = detail.smallBlind
                self.uiState.bigBlind = detail.bigBlind
                self.uiState.maxSeats = max(2, detail.maxSeats)
                self.uiState.tournamentId = detail.tournamentId
                self.uiState.tournamentName = detail.tournamentName
                self.uiState.isTournamentMode = detail.isTournamentMode
                self.uiState.tableLoadError = nil
                if !detail.isQuickSeat {
                    self.onResolvedTableInfo(detail.tableId, resolvedName, self.uiState.roomCode)
                }
                if detail.isTournamentMode {
                    self.refreshTournamentLobby()
                }
                if self.statsEnabled {
                    self.refreshTableHud()
                }

            case let .failure(err):
                let raw = err.localizedDescription
                let isNotFound = raw.contains("404") ||
                    raw.localizedCaseInsensitiveContains("not_found") ||
                    raw.localizedCaseInsensitiveContains("table not found")
                let isMissingOrForbidden = isNotFound ||
                    raw.contains("403") ||
                    raw.localizedCaseInsensitiveContains("forbidden")
                let isAuthOrMissing = isMissingOrForbidden ||
                    raw.contains("401") ||
                    raw.localizedCaseInsensitiveContains("unauthorized")
                let friendly: String
                if isNotFound {
                    friendly = self.uiState.isQuickSeat ? "This Quick Seat table has ended." : "This table has ended."
                } else if raw.contains("403") || raw.localizedCaseInsensitiveContains("forbidden") {
                    friendly = "You do not have access to this table."
                } else if raw.contains("401") || raw.localizedCaseInsensitiveContains("unauthorized") {
                    friendly = "Session expired. Please sign in again."
                } else {
                    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    friendly = trimmed.isEmpty ? "Unable to load table details." : trimmed
                }
                self.uiState.tableLoadError = friendly
                if isNotFound {
                    self.uiState.tableNotFound = true
                }
                if isAuthOrMissing {
                    self.ws.disconnect()
                }
                if isMissingOrForbidden {
                    self.onTableUnavailable()
                }
            }
        }
    }

    public func retryConnection() {
        uiState.tableLoadError = nil
        uiState.tableNotFound = false
        uiState.takenOverByOtherDevice = false
        loadTableMetadata()
        ws.connect(
            baseUrl: session.serverUrl,
            tableIdOrCode: uiState.tableIdOrCode,
            authJwt: session.accessToken,
            tokenProvider: makeWebSocketTokenProvider()
        )
    }

    public func handleForegroundResume() {
        guard !uiState.tableTerminated, !uiState.tableNotFound, !uiState.takenOverByOtherDevice, uiState.tableLoadError == nil else {
            return
        }
        if uiState.connectionState != .connected {
            uiState.rttMs = 0
        }
        loadTableMetadata()
        ws.ensureConnectedOrResync()
    }

    public func disconnect() {
        timerTask?.cancel()
        timerTask = nil
        noticeTask?.cancel()
        noticeTask = nil
        announcementTask?.cancel()
        announcementTask = nil
        pendingActionTimeoutTask?.cancel()
        pendingActionTimeoutTask = nil
        metadataTask?.cancel()
        metadataTask = nil
        hudTask?.cancel()
        hudTask = nil
        chatPreviewTask?.cancel()
        chatPreviewTask = nil
        for task in reactionTasks.values {
            task.cancel()
        }
        reactionTasks.removeAll()
        ws.disconnect()
    }

    public func cleanup() {
        disconnect()
        cancellables.removeAll()
    }

    private func startCountdownTicker() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard !Task.isCancelled, let self else { break }
                if self.uiState.connectionState == .connected {
                    self.tickCountdownsForTesting(deltaMs: 100)
                }
            }
        }
    }

    internal func tickCountdownsForTesting(deltaMs: Int = 100) {
        let next = TableStateReducer.advanceCountdowns(uiState, deltaMs: deltaMs)
        if next != uiState {
            uiState = next
        }
    }

    internal func setUiStateForTesting(_ state: TableUiState) {
        uiState = state
    }

    public func dismissNotice() {
        noticeTask?.cancel()
        uiState.noticeBanner = nil
    }

    public func dismissTournamentAnnouncement() {
        announcementTask?.cancel()
        uiState.tournamentAnnouncement = nil
    }

    public func dismissTournamentEndSheet() {
        uiState.showTournamentEndSheet = false
    }

    public func refreshTournamentLobby() {
        guard let clubId = uiState.clubId, let tid = uiState.tournamentId else { return }
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.getTournamentLobby(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                clubId: clubId,
                tournamentId: tid
            )
            guard !Task.isCancelled else { return }
            if case let .success(lobby) = res {
                self.uiState.tournamentLobby = lobby
                if self.uiState.tournamentName == nil || self.uiState.tournamentName?.isEmpty == true {
                    self.uiState.tournamentName = lobby.name
                }
                if self.uiState.tournamentHud == nil {
                    self.uiState.tournamentHud = TournamentHudUpdatePayload(
                        status: lobby.status,
                        currentLevel: lobby.currentBlinds.level,
                        currentLevelIdx: lobby.currentLevelIdx,
                        isBreak: lobby.currentBlinds.isBreak,
                        smallBlind: lobby.currentBlinds.smallBlind,
                        bigBlind: lobby.currentBlinds.bigBlind,
                        ante: lobby.currentBlinds.ante,
                        bigBlindAnte: lobby.currentBlinds.bigBlindAnte,
                        nextSmallBlind: lobby.nextBlinds?.smallBlind,
                        nextBigBlind: lobby.nextBlinds?.bigBlind,
                        nextAnte: lobby.nextBlinds?.ante,
                        nextBigBlindAnte: lobby.nextBlinds?.bigBlindAnte,
                        levelRemainingMs: lobby.levelRemainingMs,
                        playersRemaining: lobby.playersRemaining,
                        totalEntries: lobby.totalEntries,
                        activeTables: lobby.tables.filter { $0.status == .active }.count,
                        avgStack: lobby.avgStack,
                        prizePoolChips: lobby.prizePoolChips,
                        lateRegClosed: lobby.lateRegClosed,
                        handForHand: lobby.status == .handForHand,
                        paidPlaces: lobby.payouts.count
                    )
                }
            }
        }
    }

    public func fetchTournamentResults() {
        guard let clubId = uiState.clubId, let tid = uiState.tournamentId else { return }
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.getTournamentResults(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                clubId: clubId,
                tournamentId: tid
            )
            guard !Task.isCancelled else { return }
            if case let .success(results) = res {
                self.uiState.tournamentResults = results
            }
        }
    }

    public func joinClubFromTournament(clubId: Int64, tournamentId: Int64) {
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.joinClubFromTournament(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                clubId: clubId,
                tournamentId: tournamentId
            )
            switch res {
            case let .success(summary):
                let norm = summary.status.caseInsensitiveCompare("Active") == .orderedSame ? "active" : "pending"
                self.uiState.tournamentLobby?.clubMembershipStatus = norm
                self.uiState.noticeBanner = norm == "active"
                    ? "Welcome to \(summary.name)!"
                    : "Join request sent to \(summary.name)."
            case let .failure(err):
                self.uiState.noticeBanner = err.userFriendlyMessage(fallback: "Unable to join club.")
            }
        }
    }

    public func tournamentReenter() {
        guard let clubId = uiState.clubId, let tid = uiState.tournamentId, !uiState.tournamentActionBusy else { return }
        uiState.tournamentActionBusy = true
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.reenterTournament(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                clubId: clubId,
                tournamentId: tid
            )
            self.uiState.tournamentActionBusy = false
            switch res {
            case let .success(lobby):
                self.uiState.tournamentLobby = lobby
                self.uiState.tournamentElimination = nil
                self.uiState.showTournamentEndSheet = false
                self.showTransientNotice("Re-entered tournament!")
                if let movedTableId = lobby.myEntry?.tableId, movedTableId != self.uiState.numericTableId {
                    self.onTournamentTableMoved(
                        TournamentTableMovedPayload(
                            userId: self.session.userId,
                            fromTableId: self.uiState.numericTableId ?? 0,
                            fromSeat: 0,
                            toTableId: movedTableId,
                            toTableNumber: lobby.tables.first(where: { $0.tableId == movedTableId })?.tableNumber ?? 1,
                            toSeat: lobby.myEntry?.seatIdx ?? 0,
                            stackChips: lobby.myEntry?.stackChips ?? lobby.config.startingStack,
                            isFinalTable: lobby.tables.first(where: { $0.tableId == movedTableId })?.isFinalTable ?? false,
                            reason: "reenter"
                        ),
                        tid,
                        lobby.name,
                        clubId
                    )
                }
            case let .failure(err):
                self.showTransientNotice(err.userFriendlyMessage(fallback: "Could not re-enter tournament."))
            }
        }
    }

    public func tournamentRebuy() {
        guard let clubId = uiState.clubId, let tid = uiState.tournamentId, !uiState.tournamentActionBusy else { return }
        uiState.tournamentActionBusy = true
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.rebuyTournament(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                clubId: clubId,
                tournamentId: tid
            )
            self.uiState.tournamentActionBusy = false
            switch res {
            case let .success(lobby):
                self.uiState.tournamentLobby = lobby
                self.showTransientNotice("Rebuy confirmed (+\(lobby.config.rebuyChips.formatted()) play chips)")
            case let .failure(err):
                self.showTransientNotice(err.userFriendlyMessage(fallback: "Could not process rebuy."))
            }
        }
    }

    public func tournamentAddon() {
        guard let clubId = uiState.clubId, let tid = uiState.tournamentId, !uiState.tournamentActionBusy else { return }
        uiState.tournamentActionBusy = true
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.addonTournament(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                clubId: clubId,
                tournamentId: tid
            )
            self.uiState.tournamentActionBusy = false
            switch res {
            case let .success(lobby):
                self.uiState.tournamentLobby = lobby
                self.showTransientNotice("Add-on confirmed (+\(lobby.config.addonChips.formatted()) play chips)")
            case let .failure(err):
                self.showTransientNotice(err.userFriendlyMessage(fallback: "Could not process add-on."))
            }
        }
    }

    public func showNotice(_ message: String) {
        showTransientNotice(message)
    }

    private func showTransientNotice(_ raw: String) {
        let clean = Self.formatFriendlyError(raw)
        noticeTask?.cancel()
        uiState.noticeBanner = clean
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, let self else { return }
            if self.uiState.noticeBanner == clean {
                self.uiState.noticeBanner = nil
            }
        }
    }

    public static func formatFriendlyError(_ raw: String) -> String {
        if raw.localizedCaseInsensitiveContains("SeatOccupied") {
            return "That seat is already taken."
        }
        if raw.localizedCaseInsensitiveContains("PlayerAlreadySeated") ||
            raw.localizedCaseInsensitiveContains("AlreadySeated")
        {
            return "You are already seated at this table."
        }
        if raw.localizedCaseInsensitiveContains("HandInProgress") {
            return "A hand is already in progress."
        }
        if raw.localizedCaseInsensitiveContains("NotEnoughPlayers") ||
            raw.localizedCaseInsensitiveContains("InsufficientPlayers")
        {
            return "Need at least 2 players to deal."
        }
        if raw.localizedCaseInsensitiveContains("InvalidBuyin") {
            return "Buy-in is outside the table limits."
        }
        return formatUserFriendlyError(raw)
    }

    // MARK: - Table Seat & Gameplay Actions

    public func recordLastBuyInAmount(_ amount: Int64) {
        guard amount > 0 else { return }
        uiState.lastBuyInAmount = amount
    }

    public func seatAt(seatIndex: Int, buyin: Int64) {
        guard uiState.heroSeat == nil else { return }
        let idOrCode = uiState.tableIdOrCode
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.seatPlayer(
                baseUrl: self.session.serverUrl,
                authJwt: self.session.accessToken,
                tableIdOrCode: idOrCode,
                seat: seatIndex,
                buyin: buyin,
                displayName: self.session.displayName
            )
            switch res {
            case let .success(seatRes):
                if buyin > 0 {
                    self.uiState.lastBuyInAmount = buyin
                }
                if seatRes.pendingApproval {
                    self.showTransientNotice("Buy-in request sent to host for approval")
                }
            case let .failure(err):
                self.showTransientNotice(err.userFriendlyMessage(fallback: "Action failed. Please try again."))
            }
        }
    }

    public func standUp() {
        let idOrCode = uiState.tableIdOrCode
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.standUp(
                baseUrl: self.session.serverUrl,
                authJwt: self.session.accessToken,
                tableIdOrCode: idOrCode
            )
            if case let .failure(err) = res {
                self.showTransientNotice(err.userFriendlyMessage(fallback: "Action failed. Please try again."))
            }
        }
    }

    public func topUp(amount: Int64) {
        let idOrCode = uiState.tableIdOrCode
        let priorStack = uiState.heroSeat?.stack ?? 0
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.topUpAtTable(
                baseUrl: self.session.serverUrl,
                authJwt: self.session.accessToken,
                tableIdOrCode: idOrCode,
                amount: amount
            )
            switch res {
            case let .success(topUpRes):
                let targetBuyIn = priorStack <= 0
                    ? amount
                    : min(max(self.uiState.maxBuyin, priorStack + amount), priorStack + amount)
                if targetBuyIn > 0 {
                    self.uiState.lastBuyInAmount = targetBuyIn
                }
                if topUpRes.pendingApproval {
                    self.showTransientNotice("Reload request sent to host for approval")
                } else {
                    let msg = topUpRes.pending
                        ? "Queued +\(topUpRes.amount) chips (added after this hand)"
                        : "Added +\(topUpRes.amount) chips to your stack"
                    self.showTransientNotice(msg)
                }
            case let .failure(err):
                self.showTransientNotice(err.userFriendlyMessage(fallback: "Action failed. Please try again."))
            }
        }
    }

    public func toggleSitOut(_ sittingOut: Bool) {
        let idOrCode = uiState.tableIdOrCode
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.setSitOut(
                baseUrl: self.session.serverUrl,
                authJwt: self.session.accessToken,
                tableIdOrCode: idOrCode,
                sittingOut: sittingOut
            )
            if case let .failure(err) = res {
                self.showTransientNotice(err.userFriendlyMessage(fallback: "Action failed. Please try again."))
            }
        }
    }

    public func sitOut(_ sittingOut: Bool) {
        toggleSitOut(sittingOut)
    }

    public func startHand() {
        let idOrCode = uiState.tableIdOrCode
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.startHand(
                baseUrl: self.session.serverUrl,
                authJwt: self.session.accessToken,
                tableIdOrCode: idOrCode
            )
            if case let .failure(err) = res {
                self.showTransientNotice(err.userFriendlyMessage(fallback: "Action failed. Please try again."))
            }
        }
    }

    public func sendAction(_ kind: ActionKind, amount: Int64 = 0) {
        guard let msgId = ws.sendPlayerAction(
            handId: uiState.handId,
            turnToken: uiState.turnToken,
            kind: kind,
            amount: amount
        ) else {
            if isQueueableTurnAction(kind) &&
                uiState.isHeroTurn &&
                uiState.handId > 0 &&
                uiState.turnToken > 0 &&
                !uiState.tableTerminated &&
                !uiState.isPaused
            {
                let label = formatQueuedActionLabel(kind: kind, amount: amount, state: uiState)
                let queued = QueuedOfflineAction(
                    handId: uiState.handId,
                    turnToken: uiState.turnToken,
                    kind: kind,
                    amount: amount,
                    label: label
                )
                uiState.queuedOfflineAction = queued
                awaitingReconnectSync = true
                showTransientNotice("Offline — queued \(queued.label)")
            } else {
                showTransientNotice("Not connected — action not sent")
            }
            return
        }
        uiState.pendingActionMsgId = msgId
        startPendingActionTimeout(msgId: msgId)
    }

    public func cancelQueuedOfflineAction() {
        uiState.queuedOfflineAction = nil
        showTransientNotice("Queued action cancelled")
    }

    private func startPendingActionTimeout(msgId: UInt64) {
        pendingActionTimeoutTask?.cancel()
        pendingActionTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled, let self else { return }
            if self.uiState.pendingActionMsgId == msgId {
                self.uiState.pendingActionMsgId = nil
                self.showTransientNotice("Action timed out")
            }
        }
    }

    public func activateTimebank() {
        let chips = uiState.heroSeat?.timebankChips ?? 0
        guard uiState.isHeroTurn,
              !uiState.isDisconnectGrace,
              chips > 0,
              uiState.handId != 0
        else { return }
        if !ws.sendActivateTimebank(handId: uiState.handId, turnToken: uiState.turnToken) {
            showTransientNotice("Not connected — timebank not activated")
        }
    }

    internal static func resolvePreActionToggleTarget(
        requestedKind: PreActionKind,
        requestedBet: Int64,
        state: TableUiState
    ) -> (kind: PreActionKind, expectedBet: Int64)? {
        let toCall = max(0, state.currentBet - (state.heroSeat?.streetBet ?? 0))
        let isSameNonStaleKind = requestedKind == state.viewerPreAction &&
            (requestedKind != .call || state.viewerPreActionAmount >= state.currentBet)
        let isFoldAliasToggleOff = toCall > 0 && (
            (requestedKind == .fold && state.viewerPreAction == .checkOrFold) ||
            (requestedKind == .checkOrFold && state.viewerPreAction == .fold)
        )
        let isToggleOff = requestedKind == .none ||
            isSameNonStaleKind ||
            isFoldAliasToggleOff
        if isToggleOff {
            return (.none, 0)
        }
        guard state.canShowPreActions else { return nil }
        return (requestedKind, requestedKind == .call ? requestedBet : 0)
    }

    public func setPreAction(_ kind: PreActionKind, expectedBet: Int64 = 0) {
        let st = uiState
        guard let target = Self.resolvePreActionToggleTarget(
            requestedKind: kind,
            requestedBet: expectedBet,
            state: st
        ) else {
            return
        }

        uiState.viewerPreAction = target.kind
        uiState.viewerPreActionAmount = target.expectedBet

        if !ws.sendSetPreAction(handId: st.handId, kind: target.kind, expectedBet: target.expectedBet) {
            uiState.viewerPreAction = st.viewerPreAction
            uiState.viewerPreActionAmount = st.viewerPreActionAmount
            showTransientNotice("Not connected — pre-action not sent")
        }
    }

    public func listBuyinRequests() {
        let idOrCode = uiState.tableIdOrCode
        Task { [weak self] in
            guard let self else { return }
            self.uiState.buyinRequestsLoading = true
            self.uiState.buyinRequestsError = nil
            let res = await self.api.listBuyinRequests(
                baseUrl: self.session.serverUrl,
                authJwt: self.session.accessToken,
                tableIdOrCode: idOrCode
            )
            self.uiState.buyinRequestsLoading = false
            switch res {
            case let .success(items):
                self.uiState.pendingBuyinRequests = items
                self.uiState.pendingBuyinRequestCount = items.count
            case let .failure(err):
                self.uiState.buyinRequestsError = err.userFriendlyMessage(fallback: "Unable to load buy-in requests")
            }
        }
    }

    public func decideBuyinRequest(requestId: Int64, approve: Bool) {
        let idOrCode = uiState.tableIdOrCode
        Task { [weak self] in
            guard let self else { return }
            self.uiState.buyinRequestDecidingIds.insert(requestId)
            let res = await self.api.decideBuyinRequest(
                baseUrl: self.session.serverUrl,
                authJwt: self.session.accessToken,
                tableIdOrCode: idOrCode,
                requestId: requestId,
                approve: approve
            )
            self.uiState.buyinRequestDecidingIds.remove(requestId)
            switch res {
            case let .success(decision):
                self.uiState.pendingBuyinRequests.removeAll { $0.requestId == requestId }
                self.uiState.pendingBuyinRequestCount = max(0, self.uiState.pendingBuyinRequests.count)
                let kindLabel = decision.kind == "reload" ? "reload" : "buy-in"
                self.showTransientNotice(decision.approved ? "Approved \(kindLabel) request" : "Declined \(kindLabel) request")
            case let .failure(err):
                self.showTransientNotice(err.userFriendlyMessage(fallback: "Action failed. Please try again."))
                self.listBuyinRequests()
            }
        }
    }

    public func respondRit(accept: Bool) {
        ws.sendRitResponse(handId: uiState.handId, accept: accept)
        uiState.ritOffered = false
    }

    public func showCards(mask: ShowMask, customMask: Int = 0) {
        let currentHandId = uiState.handId
        ws.sendShowCards(handId: currentHandId, mask: mask, customMask: UInt32(max(0, customMask)))
        let cardCount = max(2, min(5, uiState.heroSeat?.holeCards.count ?? 2))
        let allMask = (1 << cardCount) - 1
        let existingMask = (uiState.showMuckDecidedHandId == currentHandId) ? uiState.showMuckCustomMask : 0
        let addedBits: Int = switch mask {
        case .muck: 0
        case .both: allMask
        case .first: 0b0001
        case .second: 0b0010
        case .custom: customMask
        }
        let nextMask = (existingMask | addedBits) & allMask
        let resolvedChoice: ShowMask = if mask == .muck {
            .muck
        } else if nextMask == allMask {
            .both
        } else {
            .custom
        }
        let suffix = uiState.isTerminating ? "Table closing..." : "Next hand dealing..."
        let shownLabels: [String] = (uiState.heroSeat?.holeCards ?? []).enumerated().compactMap { idx, card in
            ((nextMask & (1 << idx)) != 0) ? "\(card.rankText)\(card.suitSymbol)" : nil
        }
        let banner: String = if mask == .muck {
            "You mucked • \(suffix)"
        } else if !shownLabels.isEmpty {
            "Shown: \(shownLabels.joined(separator: " ")) • \(suffix)"
        } else {
            "Cards shown • \(suffix)"
        }
        uiState.showMuckChoice = resolvedChoice
        uiState.showMuckCustomMask = nextMask
        uiState.showMuckDecidedHandId = currentHandId
        uiState.lastActionBanner = banner
    }

    public func requestRabbitHunt() {
        ws.sendRabbitHunt(handId: uiState.handId)
    }

    public func sendChatText(_ text: String) {
        ws.sendChatText(text)
    }

    public func sendChat(_ text: String) {
        sendChatText(text)
    }

    public func sendChatReaction(_ reaction: PresetReaction) {
        ws.sendChatReaction(reactionId: reaction.id)
    }

    public func sendReaction(_ reaction: PresetReaction) {
        sendChatReaction(reaction)
    }

    public func setChatOpen(_ open: Bool) {
        if open {
            chatPreviewTask?.cancel()
            chatPreviewTask = nil
            uiState.chatOpen = true
            uiState.unreadChatCount = 0
            uiState.latestChatPreview = nil
        } else {
            uiState.chatOpen = false
        }
    }

    public func setChatMuted(_ muted: Bool) {
        if muted {
            chatPreviewTask?.cancel()
            chatPreviewTask = nil
            uiState.chatMuted = true
            uiState.unreadChatCount = 0
            uiState.latestChatPreview = nil
        } else {
            uiState.chatMuted = false
        }
    }

    public func dismissChatPreview() {
        chatPreviewTask?.cancel()
        chatPreviewTask = nil
        uiState.latestChatPreview = nil
    }

    public func loadBlockedUsers() {
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.listBlockedUsers(baseUrl: self.session.serverUrl, authJwt: self.session.accessToken)
            if case let .success(ids) = res {
                self.blockedUserIds = Set(ids)
            }
        }
    }

    public func blockUser(_ targetUserId: Int64) async -> Result<Void, Error> {
        guard targetUserId > 0, targetUserId != session.userId else { return .success(()) }
        let res = await api.blockUser(
            baseUrl: session.serverUrl,
            authJwt: session.accessToken,
            targetUserId: targetUserId
        )
        if case .success = res {
            blockedUserIds.insert(targetUserId)
            if uiState.latestChatPreview?.senderUserId == targetUserId {
                dismissChatPreview()
            }
        }
        return res
    }

    public func unblockAllUsers() async {
        let targets = Array(blockedUserIds)
        for uid in targets {
            _ = await api.unblockUser(
                baseUrl: session.serverUrl,
                authJwt: session.accessToken,
                targetUserId: uid
            )
        }
        blockedUserIds.removeAll()
    }

    public func reportChatMessage(_ message: ChatMessageUi) async -> Result<Int64, Error> {
        await api.submitAbuseReport(
            baseUrl: session.serverUrl,
            authJwt: session.accessToken,
            targetUserId: message.senderUserId,
            tableId: uiState.numericTableId,
            category: "abusive_chat",
            details: "Chat message from \(message.senderName): \(message.text)"
        )
    }

    public func sendFloorCommand(_ command: FloorCommand) {
        ws.sendFloorCommand(command)
    }

    public func kickPlayer(userId: Int64, seat: Int, reason: String = "Removed by table manager") {
        ws.sendFloorCommand(.kick(KickPlayer(userId: userId, seat: seat, banFromClub: false, reason: reason)))
    }

    public func forceSitOut(userId: Int64, seat: Int) {
        ws.sendFloorCommand(.forceSitOut(ForceSitOut(userId: userId, seat: seat)))
    }

    public func adjustStack(seat: Int, delta: Int64, reason: String = "Floor adjustment") {
        ws.sendFloorCommand(.adjustStack(AdjustStackCmd(seat: seat, delta: delta, reason: reason)))
    }

    public func approveBuyIn(requestId: String, userId: Int64, amount: Int64, approved: Bool) {
        ws.sendFloorCommand(.approveBuyIn(ApproveBuyIn(requestId: requestId, userId: userId, amount: amount, approved: approved)))
    }

    public func pauseTable(_ paused: Bool) {
        ws.sendFloorPause(paused: paused, reason: paused ? "Paused by host" : "Resumed by host")
    }

    public func togglePause() {
        pauseTable(!uiState.isPaused)
    }

    public func setCoHost(targetUserId: Int64, promote: Bool) {
        guard uiState.canManageCoHosts, targetUserId > 0, uiState.coHostBusyUserId != targetUserId else { return }
        let idOrCode = uiState.tableIdOrCode
        let serverUrl = session.serverUrl
        let token = session.accessToken
        uiState.coHostBusyUserId = targetUserId
        Task { [weak self] in
            guard let self else { return }
            let res: Result<[Int64], Error>
            if promote {
                res = await self.api.addTableCoHost(
                    baseUrl: serverUrl,
                    authJwt: token,
                    tableIdOrCode: idOrCode,
                    userId: targetUserId
                )
            } else {
                res = await self.api.removeTableCoHost(
                    baseUrl: serverUrl,
                    authJwt: token,
                    tableIdOrCode: idOrCode,
                    userId: targetUserId
                )
            }
            if self.uiState.coHostBusyUserId == targetUserId {
                self.uiState.coHostBusyUserId = nil
            }
            switch res {
            case let .success(updatedIds):
                self.uiState.coHostUserIds = Set(updatedIds)
                self.showTransientNotice(promote ? "Added Co-Host" : "Removed Co-Host")
            case let .failure(err):
                self.showTransientNotice(err.userFriendlyMessage(fallback: "Failed to update Co-Host"))
            }
        }
    }

    // MARK: - Low Credits & 2-Tap Refill

    public func dismissLowCreditsAlert() {
        if var alert = uiState.lowCreditsAlert {
            alert.dismissed = true
            uiState.lowCreditsAlert = alert
        }
    }

    public func openRefillSheet() {
        guard uiState.isFundingOwner else { return }
        uiState.refillSheetOpen = true
        uiState.refillError = nil
        reloadRefillData()
    }

    public func closeRefillSheet() {
        guard !uiState.refillSubmitting else { return }
        uiState.refillSheetOpen = false
        uiState.refillError = nil
    }

    public func loadBillingCatalog() {
        reloadRefillData()
    }

    func setFundingOwnerIdForTesting(_ ownerId: Int64?) {
        uiState.ownerId = ownerId
    }

    public func reloadRefillData() {
        guard uiState.isFundingOwner else { return }
        Task { [weak self] in
            guard let self else { return }
            self.uiState.refillLoading = true
            self.uiState.refillError = nil

            async let catalogTask = self.api.getBillingCatalog(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken
            )
            async let walletTask = self.api.getWallet(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken
            )
            if let storeBilling = self.storeBilling {
                await storeBilling.loadProducts()
                self.storeProducts = storeBilling.storeProducts
            }

            let (catalogRes, walletRes) = await (catalogTask, walletTask)
            if case let .success(catalog) = catalogRes {
                self.uiState.refillCatalog = catalog
            }
            if case let .success(wallet) = walletRes {
                self.uiState.refillWalletCenti = wallet.balanceCentiCredits
            }
            var errMsg: String?
            if case let .failure(err) = catalogRes {
                errMsg = err.localizedDescription
            } else if case let .failure(err) = walletRes {
                errMsg = err.localizedDescription
            }
            self.uiState.refillLoading = false
            self.uiState.refillError = errMsg.map { formatBillingErrorMessage($0) }
        }
    }

    public func purchaseRefillPack(_ pack: CreditPackItem) {
        guard uiState.isFundingOwner, !uiState.refillSubmitting else { return }
        let currentProducts = storeBilling?.storeProducts ?? storeProducts
        let betaEnabled = ALLOW_DEV_BILLING_OPTIONS && (uiState.refillCatalog?.betaPurchaseEnabled ?? false)
        let mode = resolvePurchaseMode(
            hasStoreProduct: currentProducts[pack.sku] != nil,
            betaPurchaseEnabled: betaEnabled
        )

        switch mode {
        case .storeIap:
            guard let storeBilling else {
                uiState.refillError = "In-app purchases are currently unavailable."
                return
            }
            Task { [weak self] in
                guard let self else { return }
                self.uiState.refillSubmitting = true
                self.uiState.refillError = nil
                let outcome = await storeBilling.purchase(sku: pack.sku, session: self.session)
                self.storeProducts = storeBilling.storeProducts
                switch outcome {
                case let .purchased(purchase):
                    self.refillIdempotencyTracker.markResolved(pack.sku)
                    let msg: String
                    if purchase.alreadyProcessed {
                        msg = "\(pack.title) already credited • Balance: \(formatCredits(purchase.newBalanceCentiCredits)) cr"
                    } else {
                        msg = "Added +\(formatCredits(purchase.creditedCentiCredits)) Credits • Balance: \(formatCredits(purchase.newBalanceCentiCredits)) cr"
                    }
                    self.handleRefillSuccess(newBalanceCenti: purchase.newBalanceCentiCredits, message: msg)
                case .cancelled:
                    self.uiState.refillSubmitting = false
                case .pending:
                    self.uiState.refillSubmitting = false
                    self.uiState.refillError = "Purchase is pending approval. Credits will be added once approved."
                case .unavailable:
                    if betaEnabled {
                        self.uiState.refillSubmitting = false
                        self.executeBetaSandboxRefill(pack)
                    } else {
                        self.uiState.refillSubmitting = false
                        self.uiState.refillError = "In-app purchase is unavailable for \(pack.title)."
                    }
                case let .failed(reason):
                    self.uiState.refillSubmitting = false
                    self.uiState.refillError = formatBillingErrorMessage(reason)
                }
            }

        case .betaSandbox:
            if ALLOW_DEV_BILLING_OPTIONS {
                executeBetaSandboxRefill(pack)
            }

        case .unavailable:
            uiState.refillError = "In-app purchases are currently unavailable on this device."
        }
    }

    private func executeBetaSandboxRefill(_ pack: CreditPackItem) {
        guard uiState.isFundingOwner, !uiState.refillSubmitting else { return }
        let idempotencyKey = refillIdempotencyTracker.keyForAttempt(pack.sku)
        Task { [weak self] in
            guard let self else { return }
            self.uiState.refillSubmitting = true
            self.uiState.refillError = nil
            let res = await self.api.purchaseCreditPack(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                productSku: pack.sku,
                idempotencyKey: idempotencyKey
            )
            switch res {
            case let .success(purchase):
                self.refillIdempotencyTracker.markResolved(pack.sku)
                let msg: String
                if purchase.alreadyProcessed {
                    msg = "\(pack.title) already credited • Balance: \(formatCredits(purchase.newBalanceCentiCredits)) cr"
                } else {
                    msg = "Added +\(formatCredits(purchase.creditedCentiCredits)) Credits • Balance: \(formatCredits(purchase.newBalanceCentiCredits)) cr"
                }
                self.handleRefillSuccess(newBalanceCenti: purchase.newBalanceCentiCredits, message: msg)
            case let .failure(err):
                self.uiState.refillSubmitting = false
                self.uiState.refillError = formatBillingErrorMessage(err.localizedDescription)
            }
        }
    }

    public func purchaseCreditsAndResume(_ pack: CreditPackItem) {
        purchaseRefillPack(pack)
    }

    public func redeemRefillPromo(_ rawCode: String, allowRemotePromo: Bool = false) {
        guard ALLOW_DEV_BILLING_OPTIONS || allowRemotePromo else { return }
        guard uiState.isFundingOwner, !uiState.refillSubmitting else { return }
        if let validationErr = validatePromoCodeInput(rawCode) {
            uiState.refillError = validationErr
            return
        }
        let normalized = normalizePromoCodeInput(rawCode)
        Task { [weak self] in
            guard let self else { return }
            self.uiState.refillSubmitting = true
            self.uiState.refillError = nil
            let res = await self.api.redeemPromoCode(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                code: normalized
            )
            switch res {
            case let .success(promo):
                let msg = "Redeemed \(promo.code): +\(formatCredits(promo.creditedCentiCredits)) cr • Balance: \(formatCredits(promo.newBalanceCentiCredits)) cr"
                self.handleRefillSuccess(newBalanceCenti: promo.newBalanceCentiCredits, message: msg)
            case let .failure(err):
                self.uiState.refillSubmitting = false
                self.uiState.refillError = formatBillingErrorMessage(err.localizedDescription)
            }
        }
    }

    public func redeemPromoAndResume(_ rawCode: String) {
        redeemRefillPromo(rawCode)
    }

    private func handleRefillSuccess(newBalanceCenti: Int64, message: String) {
        let shouldResume = uiState.isPaused && uiState.pausedZeroBalance
        uiState.refillWalletCenti = newBalanceCenti
        uiState.lowCreditsAlert = nil
        uiState.refillSheetOpen = false
        uiState.refillSubmitting = false
        uiState.refillError = nil
        showTransientNotice(message)
        if shouldResume {
            ws.sendFloorPause(paused: false, reason: "Resumed after credit refill")
        }
    }

    public func queueBombPot() {
        let ante = max(20, uiState.bigBlind * 2)
        ws.sendFloorBombPot(ante: ante, doubleBoard: true)
        showTransientNotice("Double-Board PLO Bomb Pot queued (ante \(ante))")
    }

    public func toggleStraddle(enabled: Bool) {
        guard uiState.straddleEnabled, uiState.heroSeat != nil else { return }
        ws.sendPlayerAction(
            handId: uiState.handId,
            turnToken: uiState.turnToken,
            kind: .postStraddle,
            amount: enabled ? 1 : 0
        )
        uiState.heroStraddleOptIn = enabled
        showTransientNotice(enabled ? "Auto-Straddle (2×BB) ON" : "Auto-Straddle OFF")
    }

    public func leaveQuickSeatTable() {
        let st = uiState
        guard st.isQuickSeat else { return }
        let target = st.numericTableId.map(String.init) ?? st.tableIdOrCode
        ws.disconnect()
        onTableUnavailable()
        Task { [weak self] in
            guard let self else { return }
            _ = await self.api.terminateTable(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                tableIdOrCode: target
            )
        }
    }

    public func reloadQuickSeatChips(amount: Int64 = 2000) {
        guard uiState.isQuickSeat else { return }
        topUp(amount: amount)
    }

    public func terminateTable(onTerminated: @escaping () -> Void) {
        let target = uiState.numericTableId.map(String.init) ?? uiState.tableIdOrCode
        Task { [weak self] in
            guard let self else { return }
            let res = await self.api.terminateTable(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                tableIdOrCode: target
            )
            switch res {
            case let .success(resp):
                if resp.terminated {
                    self.ws.disconnect()
                    self.onTableUnavailable()
                    onTerminated()
                } else {
                    self.uiState.isTerminating = true
                    self.uiState.lastActionBanner = "Table closing after this hand"
                }
            case let .failure(err):
                let raw = err.localizedDescription
                if raw.contains("404") ||
                    raw.localizedCaseInsensitiveContains("not_found") ||
                    raw.localizedCaseInsensitiveContains("table not found")
                {
                    self.ws.disconnect()
                    self.onTableUnavailable()
                    onTerminated()
                } else {
                    self.showNotice(raw)
                }
            }
        }
    }

    public func updateTableRules(
        variant: String,
        smallBlind: Int64,
        bigBlind: Int64,
        ante: Int64,
        minBuyin: Int64,
        maxBuyin: Int64,
        allowUtgStraddle: Bool,
        allowMississippiStraddle: Bool,
        requireBuyinApproval: Bool
    ) async -> Result<String, Error> {
        let target = uiState.numericTableId.map(String.init) ?? uiState.tableIdOrCode
        let res = await api.updateTableRules(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            tableIdOrCode: target,
            variant: variant,
            smallBlind: smallBlind,
            bigBlind: bigBlind,
            ante: ante,
            minBuyin: minBuyin,
            maxBuyin: maxBuyin,
            allowUtgStraddle: allowUtgStraddle,
            allowMississippiStraddle: allowMississippiStraddle,
            requireBuyinApproval: requireBuyinApproval
        )
        if case let .success(msg) = res {
            showNotice(msg)
        }
        return res
    }

    // MARK: - Table Intel & Smart HUD

    public func refreshTableHud(handIdOverride: UInt64? = nil, seatSignature: String? = nil) {
        guard statsEnabled, let tableId = uiState.numericTableId, tableId > 0 else { return }
        let effectiveHandId = handIdOverride ?? uiState.handId
        let effectiveSeatSig = seatSignature ?? uiState.seats
            .filter { $0.userId > 0 && $0.status != .empty }
            .sorted { $0.seat < $1.seat }
            .map { "\($0.seat):\($0.userId)" }
            .joined(separator: ",")
        lastHudTableId = tableId
        lastHudHandId = effectiveHandId
        lastHudSeatSignature = effectiveSeatSig

        hudTask?.cancel()
        hudTask = Task { [weak self] in
            guard let self else { return }
            let res = await self.api.getTableHud(
                serverUrl: self.session.serverUrl,
                token: self.session.accessToken,
                tableId: tableId
            )
            guard !Task.isCancelled else { return }
            switch res {
            case let .success(hud):
                self.uiState.tableHud = hud
            case let .failure(err):
                if err.localizedDescription.localizedCaseInsensitiveContains("stats_disabled") {
                    self.uiState.tableHud = nil
                }
            }
        }
    }

    public func fetchPlayerIntel(targetUserId: Int64, variant: String = "all") async -> Result<OpponentIntelResponse, Error> {
        await api.getPlayerIntel(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            targetUserId: targetUserId,
            clubId: uiState.clubId,
            variant: variant
        )
    }

    public func savePlayerNote(
        targetUserId: Int64,
        colorTag: String,
        noteText: String?
    ) async -> Result<UpsertPlayerNoteResponse, Error> {
        let res = await api.savePlayerNote(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            targetUserId: targetUserId,
            colorTag: colorTag,
            noteText: noteText
        )
        if case let .success(saved) = res, var hud = uiState.tableHud {
            if let idx = hud.players.firstIndex(where: { $0.userId == targetUserId }) {
                hud.players[idx].note = PlayerNoteView(
                    colorTag: saved.colorTag,
                    noteText: saved.noteText,
                    updatedAtMs: saved.updatedAtMs
                )
                uiState.tableHud = hud
            }
        }
        return res
    }

    public func getStatsEntitlement() async -> Result<StatsEntitlement, Error> {
        await api.getStatsEntitlement(serverUrl: session.serverUrl, token: session.accessToken)
    }

    public func startStatsTrial() async -> Result<StatsTrialActivationResponse, Error> {
        let res = await api.startStatsTrial(serverUrl: session.serverUrl, token: session.accessToken)
        if case .success = res {
            refreshTableHud()
        }
        return res
    }

    public func redeemStatsPass(
        passKind: String,
        idempotencyKey: String? = nil
    ) async -> Result<StatsRedeemPassResponse, Error> {
        let res = await api.redeemStatsPass(
            serverUrl: session.serverUrl,
            token: session.accessToken,
            passKind: passKind,
            idempotencyKey: idempotencyKey ?? UUID().uuidString
        )
        if case .success = res {
            refreshTableHud()
        }
        return res
    }

    public func fetchStatsWalletCenti() async -> Int64? {
        if case let .success(bal) = await api.getWalletCentiCredits(baseUrl: session.serverUrl, authJwt: session.accessToken) {
            return bal
        }
        return nil
    }
}
