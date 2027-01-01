import Combine
import Foundation

public enum WsConnectionState: String, Sendable, Equatable {
    case disconnected
    case connecting
    case connected
    case reconnecting
}

public typealias WebSocketConnectionState = WsConnectionState

public enum WsDisconnectKind: String, Sendable, Equatable {
    case none
    case localNetwork
    case serverOutage
}

public struct NetworkQualitySnapshot: Sendable, Equatable {
    public let rttMs: Int
    public let jitterMs: Int
    public let missedPings: Int
    public let recentDrops: Int
    public let quality: SignalQuality

    public init(rttMs: Int, jitterMs: Int, missedPings: Int, recentDrops: Int, quality: SignalQuality) {
        self.rttMs = rttMs
        self.jitterMs = jitterMs
        self.missedPings = missedPings
        self.recentDrops = recentDrops
        self.quality = quality
    }
}

public final class NetworkQualityTracker {
    private static let windowSize = 10
    private static let ewmaAlpha = 0.35
    private static let dropWindowMs: Int64 = 60_000
    private static let maxDropTimestamps = 20
    private static let maxRttMs: Int64 = 9_999
    private static let inFlightFairMs: Int64 = 3_000
    private static let inFlightPoorMs: Int64 = 6_000

    private var window: [Bool] = []
    private var pendingPingTsMs: Int64? = nil
    private var smoothedRttMs: Double? = nil
    private var lastRawRttMs: Int? = nil
    private var smoothedJitterMs: Double = 0
    private var unexpectedDropTimestampsMs: [Int64] = []
    private var displayedQuality: SignalQuality = .good
    private var consecutiveDegradeSamples: Int = 0
    private var consecutiveCleanPongs: Int = 0

    public init() {}

    @discardableResult
    public func onPingSent(nowMs: Int64) -> NetworkQualitySnapshot {
        if pendingPingTsMs != nil {
            appendWindow(false)
            consecutiveCleanPongs = 0
        }
        pendingPingTsMs = nowMs
        pruneDrops(nowMs: nowMs)
        let missed = missedCount()
        let drops = unexpectedDropTimestampsMs.count
        if missed >= 2 || drops >= 2 {
            displayedQuality = .poor
            consecutiveDegradeSamples = 0
            consecutiveCleanPongs = 0
        } else if missed >= 1 || drops == 1 {
            if displayedQuality == .good {
                displayedQuality = .fair
            }
            consecutiveDegradeSamples = 0
            consecutiveCleanPongs = 0
        }
        return currentSnapshot()
    }

    @discardableResult
    public func onPongReceived(clientTsMs: Int64, nowMs: Int64) -> NetworkQualitySnapshot {
        let delta: Int64
        if nowMs <= clientTsMs {
            delta = 0
        } else if clientTsMs >= 0 {
            delta = nowMs - clientTsMs
        } else {
            delta = Self.maxRttMs
        }
        let rawRtt = Int(min(delta, Self.maxRttMs))
        pendingPingTsMs = nil
        appendWindow(true)

        if let prevSmoothed = smoothedRttMs {
            smoothedRttMs = prevSmoothed * (1.0 - Self.ewmaAlpha) + Double(rawRtt) * Self.ewmaAlpha
        } else {
            smoothedRttMs = Double(rawRtt)
        }
        if let lastRaw = lastRawRttMs {
            let sampleJitter = Double(abs(rawRtt - lastRaw))
            smoothedJitterMs = max(0, smoothedJitterMs + (sampleJitter - smoothedJitterMs) / 4.0)
        }
        lastRawRttMs = rawRtt

        pruneDrops(nowMs: nowMs)
        let missed = missedCount()
        let drops = unexpectedDropTimestampsMs.count

        // Hard degrade (immediate)
        if missed >= 2 || drops >= 2 {
            displayedQuality = .poor
            consecutiveDegradeSamples = 0
            consecutiveCleanPongs = 0
            return currentSnapshot()
        }
        if (missed >= 1 || drops == 1) && displayedQuality == .good {
            displayedQuality = .fair
            consecutiveDegradeSamples = 0
            consecutiveCleanPongs = 0
        }

        let rtt = Int((smoothedRttMs ?? 0).rounded())
        let jitter = Int(smoothedJitterMs.rounded())
        let softTarget: SignalQuality
        if rtt >= 1000 || jitter >= 450 {
            softTarget = .poor
        } else if rtt >= 450 || jitter >= 200 {
            softTarget = .fair
        } else {
            softTarget = .good
        }

        // Soft degrade on RTT / Jitter alone (3 consecutive degraded pongs required)
        if softTarget.rawValue > displayedQuality.rawValue {
            consecutiveCleanPongs = 0
            consecutiveDegradeSamples += 1
            if consecutiveDegradeSamples >= 3 {
                displayedQuality = softTarget
                consecutiveDegradeSamples = 0
            }
            return currentSnapshot()
        }

        consecutiveDegradeSamples = 0

        // Step-wise recovery (2 consecutive clean pongs per step)
        switch displayedQuality {
        case .poor:
            if rtt < 800 && jitter < 350 && missed < 2 && drops < 2 {
                consecutiveCleanPongs += 1
                if consecutiveCleanPongs >= 2 {
                    displayedQuality = .fair
                    consecutiveCleanPongs = 0
                }
            } else {
                consecutiveCleanPongs = 0
            }
        case .fair:
            if rtt < 380 && jitter < 160 && missed == 0 && drops == 0 {
                consecutiveCleanPongs += 1
                if consecutiveCleanPongs >= 2 {
                    displayedQuality = .good
                    consecutiveCleanPongs = 0
                }
            } else {
                consecutiveCleanPongs = 0
            }
        case .good:
            consecutiveCleanPongs = 0
        }

        return currentSnapshot()
    }

    @discardableResult
    public func onTick(nowMs: Int64) -> NetworkQualitySnapshot {
        pruneDrops(nowMs: nowMs)
        let age = pendingPingTsMs.map { max(0, nowMs - $0) } ?? 0
        let missed = missedCount()
        let drops = unexpectedDropTimestampsMs.count
        if age >= Self.inFlightPoorMs || missed >= 2 || drops >= 2 {
            displayedQuality = .poor
            consecutiveDegradeSamples = 0
            consecutiveCleanPongs = 0
        } else if (age >= Self.inFlightFairMs || missed >= 1 || drops == 1) && displayedQuality == .good {
            displayedQuality = .fair
            consecutiveDegradeSamples = 0
            consecutiveCleanPongs = 0
        }
        return currentSnapshot()
    }

    @discardableResult
    public func onUnexpectedDrop(nowMs: Int64) -> NetworkQualitySnapshot {
        pruneDrops(nowMs: nowMs)
        unexpectedDropTimestampsMs.append(nowMs)
        if unexpectedDropTimestampsMs.count > Self.maxDropTimestamps {
            unexpectedDropTimestampsMs.removeFirst(unexpectedDropTimestampsMs.count - Self.maxDropTimestamps)
        }
        pendingPingTsMs = nil
        displayedQuality = .poor
        consecutiveDegradeSamples = 0
        consecutiveCleanPongs = 0
        return currentSnapshot()
    }

    @discardableResult
    public func reset(preserveDrops: Bool) -> NetworkQualitySnapshot {
        window.removeAll()
        pendingPingTsMs = nil
        smoothedRttMs = nil
        lastRawRttMs = nil
        smoothedJitterMs = 0
        if !preserveDrops {
            unexpectedDropTimestampsMs.removeAll()
        }
        displayedQuality = (preserveDrops && !unexpectedDropTimestampsMs.isEmpty) ? .fair : .good
        consecutiveDegradeSamples = 0
        consecutiveCleanPongs = 0
        return currentSnapshot()
    }

    private func appendWindow(_ acked: Bool) {
        window.append(acked)
        if window.count > Self.windowSize {
            window.removeFirst(window.count - Self.windowSize)
        }
    }

    private func pruneDrops(nowMs: Int64) {
        unexpectedDropTimestampsMs.removeAll { nowMs - $0 >= Self.dropWindowMs }
    }

    private func missedCount() -> Int {
        window.reduce(0) { $0 + ($1 ? 0 : 1) }
    }

    private func currentSnapshot() -> NetworkQualitySnapshot {
        NetworkQualitySnapshot(
            rttMs: Int((smoothedRttMs ?? 0).rounded()),
            jitterMs: Int(smoothedJitterMs.rounded()),
            missedPings: missedCount(),
            recentDrops: unexpectedDropTimestampsMs.count,
            quality: displayedQuality
        )
    }
}

private final class WsDelegateProxy: NSObject, URLSessionWebSocketDelegate, @unchecked Sendable {
    private let onOpen: @Sendable (URLSessionWebSocketTask) -> Void
    private let onClose: @Sendable (URLSessionWebSocketTask, URLSessionWebSocketTask.CloseCode, Data?) -> Void
    private let onError: @Sendable (URLSessionTask, Error?) -> Void

    init(
        onOpen: @escaping @Sendable (URLSessionWebSocketTask) -> Void,
        onClose: @escaping @Sendable (URLSessionWebSocketTask, URLSessionWebSocketTask.CloseCode, Data?) -> Void,
        onError: @escaping @Sendable (URLSessionTask, Error?) -> Void
    ) {
        self.onOpen = onOpen
        self.onClose = onClose
        self.onError = onError
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didOpenWithProtocol protocol: String?
    ) {
        onOpen(webSocketTask)
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        onClose(webSocketTask, closeCode, reason)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        onError(task, error)
    }
}

@MainActor
public final class PokerWebSocketClient: ObservableObject {
    public static let heartbeatIntervalSec: TimeInterval = 5.0
    public static let staleConnectionTimeoutSec: TimeInterval = 20.0
    public static let foregroundStaleThresholdSec: TimeInterval = 12.0

    private var activeHeartbeatIntervalSec: TimeInterval = 5.0
    private var activeStaleTimeoutSec: TimeInterval = 20.0
    private var activeForegroundStaleSec: TimeInterval = 12.0
    private var activeConnectivityProbeUrl: String = "https://cp.cloudflare.com/generate_204"

    public func applyRemoteConfig(_ config: RemoteConfig) {
        activeHeartbeatIntervalSec = TimeInterval(config.limits.ws.heartbeatIntervalMs) / 1000.0
        activeStaleTimeoutSec = TimeInterval(config.limits.ws.staleTimeoutMs) / 1000.0
        activeForegroundStaleSec = TimeInterval(config.limits.ws.foregroundStaleMs) / 1000.0
        activeConnectivityProbeUrl = config.urls.connectivityProbeUrl
    }

    @Published public private(set) var connectionState: WsConnectionState = .disconnected {
        didSet {
            if oldValue != connectionState {
                DiagnosticBreadcrumbBuffer.shared.record(
                    category: "ws",
                    message: "state=\(connectionState) table=\(targetTableId) seq=\(lastSeenSeq)"
                )
            }
        }
    }
    @Published public private(set) var disconnectKind: WsDisconnectKind = .none {
        didSet {
            if oldValue != disconnectKind, disconnectKind != .none {
                DiagnosticBreadcrumbBuffer.shared.record(
                    category: "ws",
                    message: "disconnectKind=\(disconnectKind) table=\(targetTableId)"
                )
            }
        }
    }
    @Published public private(set) var rttMs: Int = 0
    @Published public private(set) var networkQuality: SignalQuality? = nil
    @Published public private(set) var disconnectReason: String?
    @Published public private(set) var tableNotFound: Bool = false

    private let qualityTracker = NetworkQualityTracker()
    private var isForegroundReconnect = false

    public let envelopesPublisher = PassthroughSubject<ServerEnvelope, Never>()
    public let tournamentEventsPublisher = PassthroughSubject<TournamentWsEnvelope, Never>()

    private var streamContinuations: [UUID: AsyncStream<ServerEnvelope>.Continuation] = [:]

    private var urlSession: URLSession?
    private var delegateProxy: WsDelegateProxy?
    private var activeTask: URLSessionWebSocketTask?
    private var isSocketOpen = false

    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var healthProbeTask: Task<Void, Never>?
    private var tokenResolveTask: Task<Void, Never>?
    private var resyncTask: Task<Void, Never>?

    private var msgIdCounter: UInt64 = 1
    private var closedByUser = false
    private var lastSeenSeq: UInt64 = 0
    private var reconnectAttempts = 0
    private var receivedFrameSinceOpen = false
    private var lastDropWasUnacknowledged = false
    private var lastReceivedFrameAt: Date = Date()
    private var lastHealthProbeAt: Date = .distantPast
    private var targetBaseUrl = ""
    private var targetTableId = ""
    private var targetJwt = ""
    private var tokenProvider: (@Sendable (_ failedJwt: String?) async -> String?)?

    public init() {}

    deinit {
        receiveTask?.cancel()
        heartbeatTask?.cancel()
        reconnectTask?.cancel()
        healthProbeTask?.cancel()
        tokenResolveTask?.cancel()
        resyncTask?.cancel()
        for cont in streamContinuations.values {
            cont.finish()
        }
        streamContinuations.removeAll()
        activeTask?.cancel(with: .goingAway, reason: nil)
        urlSession?.invalidateAndCancel()
    }

    public func makeEnvelopeStream() -> AsyncStream<ServerEnvelope> {
        let id = UUID()
        return AsyncStream { continuation in
            streamContinuations[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.streamContinuations.removeValue(forKey: id)
                }
            }
        }
    }

    public func connect(baseUrl: String, tableIdOrCode: String, authJwt: String) {
        connect(baseUrl: baseUrl, tableIdOrCode: tableIdOrCode, authJwt: authJwt, tokenProvider: nil)
    }

    public func connect(
        baseUrl: String,
        tableIdOrCode: String,
        authJwt: String,
        tokenProvider: (@Sendable (_ failedJwt: String?) async -> String?)?
    ) {
        closedByUser = false
        disconnectReason = nil
        tableNotFound = false
        var cleanBase = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleanBase.hasSuffix("/") { cleanBase.removeLast() }
        targetBaseUrl = cleanBase
        targetTableId = tableIdOrCode.trimmingCharacters(in: .whitespacesAndNewlines)
        targetJwt = authJwt.trimmingCharacters(in: .whitespacesAndNewlines)
        self.tokenProvider = tokenProvider
        lastSeenSeq = 0
        reconnectAttempts = 0
        receivedFrameSinceOpen = false
        lastDropWasUnacknowledged = false
        openSocket(isReconnect: false)
    }

    public func disconnect() {
        closedByUser = true
        isForegroundReconnect = false
        teardownSocket(reason: "User left table")
        connectionState = .disconnected
    }

    public func ensureConnectedOrResync() {
        guard !closedByUser, !targetBaseUrl.isEmpty, !targetTableId.isEmpty else { return }

        if connectionState == .disconnected || connectionState == .reconnecting || !isSocketOpen || activeTask == nil {
            reconnectAttempts = 0
            isForegroundReconnect = true
            openSocket(isReconnect: true)
            isForegroundReconnect = false
            return
        }

        guard let task = activeTask else {
            reconnectAttempts = 0
            isForegroundReconnect = true
            openSocket(isReconnect: true)
            isForegroundReconnect = false
            return
        }

        if Date().timeIntervalSince(lastReceivedFrameAt) >= activeForegroundStaleSec {
            reconnectAttempts = 0
            isForegroundReconnect = true
            openSocket(isReconnect: true)
            isForegroundReconnect = false
            return
        }

        let ping = ProtoCodec.encodePing(clientMsgId: nextMsgId(), clientTsMs: Self.currentTimeMs())
        sendBinary(ping, on: task)
        task.sendPing { [weak self] error in
            guard let error else { return }
            Task { @MainActor [weak self] in
                guard let self, self.isCurrentTask(task), !self.closedByUser else { return }
                self.reconnectAttempts = 0
                self.handleSocketError(task, error: error)
            }
        }
    }

    internal func setLastReceivedFrameAtForTesting(_ date: Date) {
        lastReceivedFrameAt = date
    }

    private func teardownSocket(reason: String) {
        reconnectTask?.cancel()
        reconnectTask = nil
        tokenResolveTask?.cancel()
        tokenResolveTask = nil
        resyncTask?.cancel()
        resyncTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        isSocketOpen = false

        let oldTask = activeTask
        activeTask = nil
        oldTask?.cancel(with: .normalClosure, reason: Data(reason.utf8))

        let oldSession = urlSession
        urlSession = nil
        delegateProxy = nil
        oldSession?.invalidateAndCancel()
    }

    private func openSocket(isReconnect: Bool) {
        teardownSocket(reason: "Reopening")
        guard !closedByUser else { return }

        publishQuality(qualityTracker.reset(preserveDrops: isReconnect))
        connectionState = isReconnect ? .reconnecting : .connecting

        let shouldResolveToken = (isReconnect || JwtExpirationHelper.isExpiringOrExpired(jwt: targetJwt)) && tokenProvider != nil
        if shouldResolveToken, let provider = tokenProvider {
            let failedJwt: String? = (isReconnect && lastDropWasUnacknowledged) ? targetJwt : nil
            tokenResolveTask = Task { @MainActor [weak self] in
                let resolved = await provider(failedJwt)
                guard let self, !Task.isCancelled, !self.closedByUser else { return }
                guard let resolved else {
                    if isReconnect {
                        self.probeHealthzForDisconnectKind()
                        self.scheduleReconnect()
                    } else {
                        self.connectionState = .disconnected
                    }
                    return
                }
                let clean = resolved.trimmingCharacters(in: .whitespacesAndNewlines)
                if clean.isEmpty {
                    if isReconnect {
                        self.probeHealthzForDisconnectKind()
                        self.scheduleReconnect()
                    } else {
                        self.connectionState = .disconnected
                    }
                    return
                }
                self.targetJwt = clean
                self.startWebSocketConnection()
            }
            return
        }

        startWebSocketConnection()
    }

    private func startWebSocketConnection() {
        guard !closedByUser else { return }

        let wsUrlString = Self.toWebSocketUrl(baseUrl: targetBaseUrl, tableIdOrCode: targetTableId)
        guard let wsUrl = URL(string: wsUrlString) else {
            connectionState = .disconnected
            return
        }

        let proxy = WsDelegateProxy(
            onOpen: { [weak self] task in
                Task { @MainActor [weak self] in
                    self?.handleSocketOpen(task)
                }
            },
            onClose: { [weak self] task, closeCode, reason in
                Task { @MainActor [weak self] in
                    self?.handleSocketClosed(task, closeCode: closeCode, reason: reason)
                }
            },
            onError: { [weak self] task, error in
                Task { @MainActor [weak self] in
                    if let error {
                        self?.handleSocketError(task, error: error)
                    }
                }
            }
        )

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10.0
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config, delegate: proxy, delegateQueue: nil)
        var wsRequest = URLRequest(url: wsUrl)
        let appVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
        let appBuild = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
        wsRequest.setValue("ios", forHTTPHeaderField: "X-Platform")
        wsRequest.setValue("ios", forHTTPHeaderField: "X-App-Platform")
        wsRequest.setValue(appVersion, forHTTPHeaderField: "X-App-Version")
        wsRequest.setValue(appBuild, forHTTPHeaderField: "X-App-Build")
        wsRequest.setValue(InstallDeviceIdentity.installDeviceId(), forHTTPHeaderField: "X-Device-Id")
        wsRequest.setValue("AceKicker-iOS/\(appVersion) (\(appBuild))", forHTTPHeaderField: "User-Agent")
        let task = session.webSocketTask(with: wsRequest)

        self.delegateProxy = proxy
        self.urlSession = session
        self.activeTask = task
        task.resume()
    }

    private func isCurrentTask(_ task: URLSessionTask) -> Bool {
        activeTask === task
    }

    private func handleSocketOpen(_ task: URLSessionWebSocketTask) {
        guard isCurrentTask(task), !closedByUser else { return }
        reconnectAttempts = 0
        receivedFrameSinceOpen = false
        lastReceivedFrameAt = Date()
        isSocketOpen = true
        healthProbeTask?.cancel()
        healthProbeTask = nil
        disconnectKind = .none
        connectionState = .connected

        let joinFrame = ProtoCodec.encodeJoinOrResume(
            clientMsgId: nextMsgId(),
            tableId: targetTableId,
            authJwt: targetJwt,
            lastSeenServerSeq: lastSeenSeq,
            takeOver: true,
            protocolVersion: 1
        )
        sendBinary(joinFrame, on: task)
        startHeartbeat(on: task)
        startReceiveLoop(on: task)
    }

    private func handleSocketClosed(
        _ task: URLSessionWebSocketTask,
        closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        guard isCurrentTask(task) else { return }
        let reasonText = reason.flatMap { String(data: $0, encoding: .utf8) }?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""
        if reasonText == "table_not_found" || reasonText.contains("table not found") {
            closedByUser = true
            tableNotFound = true
            cleanupAfterDrop(forceNonAuthDrop: true)
            return
        }
        let isKnownNonAuthClose = reasonText == "table_not_found" || reasonText == "not_a_club_member"
        if closeCode == .goingAway || reasonText.contains("restart") || reasonText.contains("maintenance") {
            disconnectKind = .serverOutage
        } else if !closedByUser && disconnectKind == .none {
            disconnectKind = .localNetwork
        }
        cleanupAfterDrop(forceNonAuthDrop: isKnownNonAuthClose)
    }

    private func handleSocketError(_ task: URLSessionTask, error: Error) {
        guard isCurrentTask(task) else { return }
        if let httpResp = task.response as? HTTPURLResponse, httpResp.statusCode == 404 {
            closedByUser = true
            tableNotFound = true
            cleanupAfterDrop(forceNonAuthDrop: true)
            return
        }
        if let httpResp = task.response as? HTTPURLResponse,
           (502...504).contains(httpResp.statusCode) {
            disconnectKind = .serverOutage
        } else if let urlErr = error as? URLError,
                  urlErr.code == .badServerResponse {
            disconnectKind = .serverOutage
        } else if !closedByUser && disconnectKind == .none {
            disconnectKind = .localNetwork
        }
        cleanupAfterDrop()
    }

    private func cleanupAfterDrop(forceNonAuthDrop: Bool = false) {
        lastDropWasUnacknowledged = !forceNonAuthDrop && !receivedFrameSinceOpen
        heartbeatTask?.cancel()
        heartbeatTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        resyncTask?.cancel()
        resyncTask = nil
        isSocketOpen = false
        activeTask = nil
        urlSession?.invalidateAndCancel()
        urlSession = nil
        delegateProxy = nil

        if closedByUser {
            healthProbeTask?.cancel()
            healthProbeTask = nil
            connectionState = .disconnected
        } else {
            if !isForegroundReconnect {
                publishQuality(qualityTracker.onUnexpectedDrop(nowMs: Int64(Self.currentTimeMs())))
            }
            probeHealthzForDisconnectKind()
            scheduleReconnect()
        }
    }

    private func startReceiveLoop(on task: URLSessionWebSocketTask) {
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard let self, !Task.isCancelled else { break }
                    guard self.isCurrentTask(task) else { break }
                    switch message {
                    case let .data(data):
                        self.handleBinaryFrame(data, on: task)
                    case let .string(text):
                        self.receivedFrameSinceOpen = true
                        self.lastReceivedFrameAt = Date()
                        if let tEnv = TournamentWsEnvelope.parse(jsonText: text) {
                            self.tournamentEventsPublisher.send(tEnv)
                        } else {
                            DiagnosticBreadcrumbBuffer.shared.record(
                                category: "ws.decode",
                                message: "tournament_json_failed bytes=\(text.utf8.count) table=\(self.targetTableId)"
                            )
                        }
                    @unknown default:
                        break
                    }
                } catch {
                    guard let self, !Task.isCancelled else { break }
                    if self.isCurrentTask(task) {
                        self.cleanupAfterDrop()
                    }
                    break
                }
            }
        }
    }

    private func handleBinaryFrame(_ data: Data, on task: URLSessionWebSocketTask) {
        let env: ServerEnvelope
        do {
            env = try ProtoCodec.decodeServerEnvelope(data)
        } catch {
            DiagnosticBreadcrumbBuffer.shared.record(
                category: "ws.decode",
                message: "proto_failed bytes=\(data.count) table=\(targetTableId) err=\(type(of: error))"
            )
            return
        }
        receivedFrameSinceOpen = true
        lastReceivedFrameAt = Date()

        if case let .notice(notice) = env.payload {
            switch notice {
            case .needsSnapshotResync:
                lastSeenSeq = 0
                if let provider = tokenProvider {
                    let currentJwt = targetJwt
                    resyncTask?.cancel()
                    resyncTask = Task { @MainActor [weak self] in
                        let resolved = await provider(nil)
                        guard let self, !Task.isCancelled, self.isCurrentTask(task), self.isSocketOpen, !self.closedByUser else {
                            return
                        }
                        if let resolved {
                            let clean = resolved.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !clean.isEmpty {
                                self.targetJwt = clean
                            }
                        } else {
                            self.targetJwt = currentJwt
                        }
                        let resyncFrame = ProtoCodec.encodeJoinOrResume(
                            clientMsgId: self.nextMsgId(),
                            tableId: self.targetTableId,
                            authJwt: self.targetJwt,
                            lastSeenServerSeq: 0,
                            takeOver: true,
                            protocolVersion: 1
                        )
                        self.sendBinary(resyncFrame, on: task)
                    }
                } else {
                    let resyncFrame = ProtoCodec.encodeJoinOrResume(
                        clientMsgId: nextMsgId(),
                        tableId: targetTableId,
                        authJwt: targetJwt,
                        lastSeenServerSeq: 0,
                        takeOver: true,
                        protocolVersion: 1
                    )
                    sendBinary(resyncFrame, on: task)
                }
                emit(env)
                return

            case let .takenOverByNewDevice(message):
                closedByUser = true
                disconnectReason = message
                teardownSocket(reason: "Taken over by another device")
                connectionState = .disconnected
                emit(env)
                return

            case .lowCredits, .tablePaused, .moderation:
                break
            }
        }

        if case .snapshot = env.payload {
            if env.serverSeq > 0 {
                lastSeenSeq = env.serverSeq
                let ack = ProtoCodec.encodeAckSeq(clientMsgId: nextMsgId(), lastReceivedServerSeq: lastSeenSeq)
                sendBinary(ack, on: task)
            } else if lastSeenSeq > 0 {
                let ack = ProtoCodec.encodeAckSeq(clientMsgId: nextMsgId(), lastReceivedServerSeq: lastSeenSeq)
                sendBinary(ack, on: task)
            }
        } else if env.serverSeq > lastSeenSeq {
            lastSeenSeq = env.serverSeq
            let ack = ProtoCodec.encodeAckSeq(clientMsgId: nextMsgId(), lastReceivedServerSeq: lastSeenSeq)
            sendBinary(ack, on: task)
        }

        if case let .pong(pong) = env.payload {
            let nowMs = Int64(Self.currentTimeMs())
            let clientTsMs = Int64(clamping: pong.clientTsMs)
            publishQuality(qualityTracker.onPongReceived(clientTsMs: clientTsMs, nowMs: nowMs))
        }

        emit(env)
    }

    private func publishQuality(_ snap: NetworkQualitySnapshot) {
        rttMs = snap.rttMs
        networkQuality = snap.quality
    }

    private func emit(_ env: ServerEnvelope) {
        envelopesPublisher.send(env)
        for cont in streamContinuations.values {
            cont.yield(env)
        }
    }

    private func startHeartbeat(on task: URLSessionWebSocketTask) {
        heartbeatTask?.cancel()
        let intervalSec = max(2.0, min(30.0, activeHeartbeatIntervalSec))
        let intervalMs = Int64((intervalSec * 1000.0).rounded())
        let subTickNanos: UInt64 = 1_000_000_000
        heartbeatTask = Task { [weak self] in
            var elapsedSinceLastPingMs: Int64 = intervalMs
            while !Task.isCancelled {
                guard let self, self.isCurrentTask(task), self.isSocketOpen, !self.closedByUser else { break }
                if Date().timeIntervalSince(self.lastReceivedFrameAt) > self.activeStaleTimeoutSec {
                    self.cleanupAfterDrop()
                    break
                }
                let nowMs = Int64(Self.currentTimeMs())
                if elapsedSinceLastPingMs >= intervalMs {
                    let ping = ProtoCodec.encodePing(clientMsgId: self.nextMsgId(), clientTsMs: UInt64(max(0, nowMs)))
                    self.sendBinary(ping, on: task)
                    self.publishQuality(self.qualityTracker.onPingSent(nowMs: nowMs))
                    elapsedSinceLastPingMs = 0
                } else {
                    self.publishQuality(self.qualityTracker.onTick(nowMs: nowMs))
                }
                try? await Task.sleep(nanoseconds: subTickNanos)
                elapsedSinceLastPingMs += 1_000
            }
        }
    }

    private func scheduleReconnect() {
        connectionState = .reconnecting
        reconnectTask?.cancel()
        let attempt = reconnectAttempts
        reconnectAttempts += 1
        let baseBackoffSec = min(8.0, 1.0 * pow(2.0, Double(min(attempt, 3))))
        let backoffSec = baseBackoffSec + Double.random(in: 0...(baseBackoffSec * 0.25))
        let nanos = UInt64(backoffSec * 1_000_000_000)
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: nanos)
            guard let self, !Task.isCancelled, !self.closedByUser else { return }
            self.openSocket(isReconnect: true)
        }
    }

    private func nextMsgId() -> UInt64 {
        let id = msgIdCounter
        msgIdCounter &+= 1
        return id
    }

    private static func currentTimeMs() -> UInt64 {
        UInt64(Date().timeIntervalSince1970 * 1000.0)
    }

    @discardableResult
    private func sendBinary(_ data: Data, on task: URLSessionWebSocketTask) -> Bool {
        guard isSocketOpen, activeTask === task else { return false }
        task.send(.data(data)) { [weak self] error in
            guard let error else { return }
            Task { @MainActor [weak self] in
                self?.handleSocketError(task, error: error)
            }
        }
        return true
    }

    @discardableResult
    public func sendEnvelope(_ data: Data) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        return sendBinary(data, on: task)
    }

    @discardableResult
    public func sendPlayerAction(
        handId: UInt64,
        turnToken: UInt64,
        kind: ActionKind,
        amount: Int64 = 0
    ) -> UInt64? {
        guard let task = activeTask, isSocketOpen else { return nil }
        let msgId = nextMsgId()
        let frame = ProtoCodec.encodePlayerAction(
            clientMsgId: msgId,
            handId: handId,
            turnToken: turnToken,
            actionKind: kind,
            amount: amount
        )
        return sendBinary(frame, on: task) ? msgId : nil
    }

    @discardableResult
    public func sendAction(
        handId: UInt64,
        turnToken: UInt64,
        kind: ActionKind,
        amount: Int64 = 0
    ) -> Bool {
        sendPlayerAction(handId: handId, turnToken: turnToken, kind: kind, amount: amount) != nil
    }

    @discardableResult
    public func sendRitResponse(handId: UInt64, accept: Bool) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeRitResponse(clientMsgId: nextMsgId(), handId: handId, accept: accept)
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendShowCards(handId: UInt64, mask: ShowMask, customMask: UInt32 = 0) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeShowCards(
            clientMsgId: nextMsgId(),
            handId: handId,
            mask: mask,
            customMask: customMask
        )
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendRabbitHunt(handId: UInt64) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeRabbitHunt(clientMsgId: nextMsgId(), handId: handId)
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendChatText(_ text: String, targetSeat: Int? = nil) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeChatText(clientMsgId: nextMsgId(), text: trimmed, targetSeat: targetSeat)
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendChatReaction(reactionId: Int, targetSeat: Int? = nil) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeChatReaction(
            clientMsgId: nextMsgId(),
            reactionId: reactionId,
            targetSeat: targetSeat
        )
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendFloorPause(paused: Bool, reason: String) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeFloorPause(clientMsgId: nextMsgId(), paused: paused, reason: reason)
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendFloorBombPot(ante: Int64, doubleBoard: Bool) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeFloorBombPot(clientMsgId: nextMsgId(), ante: ante, doubleBoard: doubleBoard)
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendFloorCommand(_ command: FloorCommand) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeFloorCommand(clientMsgId: nextMsgId(), command: command)
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendActivateTimebank(handId: UInt64, turnToken: UInt64) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeActivateTimebank(
            clientMsgId: nextMsgId(),
            handId: handId,
            turnToken: turnToken
        )
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendSetPreAction(handId: UInt64, kind: PreActionKind, expectedBet: Int64 = 0) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeSetPreAction(
            clientMsgId: nextMsgId(),
            handId: handId,
            kind: kind,
            expectedBet: expectedBet
        )
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendSeedCommit(handId: UInt64, clientCommit: Data) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeSeedCommit(
            clientMsgId: nextMsgId(),
            handId: handId,
            clientCommit: clientCommit
        )
        return sendBinary(frame, on: task)
    }

    @discardableResult
    public func sendSeedReveal(handId: UInt64, clientSecret: Data) -> Bool {
        guard let task = activeTask, isSocketOpen else { return false }
        let frame = ProtoCodec.encodeSeedReveal(
            clientMsgId: nextMsgId(),
            handId: handId,
            clientSecret: clientSecret
        )
        return sendBinary(frame, on: task)
    }

    private func probeHealthzForDisconnectKind() {
        guard let url = Self.toHealthzUrl(baseUrl: targetBaseUrl) else { return }
        let now = Date()
        if disconnectKind == .serverOutage && now.timeIntervalSince(lastHealthProbeAt) < 5.0 {
            return
        }
        lastHealthProbeAt = now
        healthProbeTask?.cancel()
        healthProbeTask = Task { @MainActor [weak self] in
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 2.5
            let healthzFailedOrOutage: Bool
            do {
                let (_, response) = try await URLSession.shared.data(for: req)
                if let httpResp = response as? HTTPURLResponse,
                   (200...399).contains(httpResp.statusCode) {
                    healthzFailedOrOutage = false
                } else {
                    healthzFailedOrOutage = true
                }
            } catch {
                healthzFailedOrOutage = true
            }
            guard let self, !Task.isCancelled, !self.closedByUser, self.connectionState != .connected else { return }
            if !healthzFailedOrOutage {
                return
            }
            let probeUrl = self.activeConnectivityProbeUrl
            let internetUp = await Self.isPublicInternetReachable(probeUrlString: probeUrl)
            guard !Task.isCancelled, !self.closedByUser, self.connectionState != .connected else { return }
            self.disconnectKind = internetUp ? .serverOutage : .localNetwork
        }
    }

    private nonisolated static func isPublicInternetReachable(probeUrlString: String = "https://cp.cloudflare.com/generate_204") async -> Bool {
        guard let url = URL(string: probeUrlString) else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 2.0
        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            if let httpResp = response as? HTTPURLResponse {
                return (200...399).contains(httpResp.statusCode)
            }
            return false
        } catch {
            return false
        }
    }

    private nonisolated static func toHealthzUrl(baseUrl: String) -> URL? {
        var trimmed = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        let httpBase: String
        if lower.hasPrefix("https://") || lower.hasPrefix("http://") {
            httpBase = trimmed
        } else if lower.hasPrefix("wss://") {
            httpBase = "https://" + String(trimmed.dropFirst(6))
        } else if lower.hasPrefix("ws://") {
            httpBase = "http://" + String(trimmed.dropFirst(5))
        } else {
            httpBase = "https://\(trimmed)"
        }
        return URL(string: "\(httpBase)/healthz")
    }

    public nonisolated static func toWebSocketUrl(baseUrl: String, tableIdOrCode: String) -> String {
        var trimmed = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        let lower = trimmed.lowercased()
        let wsBase: String
        if lower.hasPrefix("https://") {
            wsBase = "wss://" + String(trimmed.dropFirst(8))
        } else if lower.hasPrefix("http://") {
            wsBase = "ws://" + String(trimmed.dropFirst(7))
        } else if lower.hasPrefix("wss://") {
            wsBase = "wss://" + String(trimmed.dropFirst(6))
        } else if lower.hasPrefix("ws://") {
            wsBase = "ws://" + String(trimmed.dropFirst(5))
        } else {
            wsBase = "wss://\(trimmed)"
        }
        let cleanTableId = tableIdOrCode.trimmingCharacters(in: .whitespacesAndNewlines)
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+")
        let encoded = cleanTableId.addingPercentEncoding(withAllowedCharacters: allowed) ?? cleanTableId
        return "\(wsBase)/ws?table_id=\(encoded)"
    }

    public nonisolated static func buildWebSocketUrl(baseUrl: String, tableId: String) -> String {
        toWebSocketUrl(baseUrl: baseUrl, tableIdOrCode: tableId)
    }

    public nonisolated static func toTournamentWebSocketUrl(
        baseUrl: String,
        tournamentId: Int64,
        inviteCode: String? = nil
    ) -> String {
        var trimmed = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        let lower = trimmed.lowercased()
        let wsBase: String
        if lower.hasPrefix("https://") {
            wsBase = "wss://" + String(trimmed.dropFirst(8))
        } else if lower.hasPrefix("http://") {
            wsBase = "ws://" + String(trimmed.dropFirst(7))
        } else if lower.hasPrefix("wss://") {
            wsBase = "wss://" + String(trimmed.dropFirst(6))
        } else if lower.hasPrefix("ws://") {
            wsBase = "ws://" + String(trimmed.dropFirst(5))
        } else {
            wsBase = "wss://\(trimmed)"
        }
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+")
        let invSuffix: String
        if let code = inviteCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            let encCode = code.uppercased().addingPercentEncoding(withAllowedCharacters: allowed) ?? code.uppercased()
            invSuffix = "&invite_code=\(encCode)"
        } else {
            invSuffix = ""
        }
        return "\(wsBase)/ws?tournament_id=\(tournamentId)\(invSuffix)"
    }
}

/// Lightweight observer WebSocket client for tournament lobby updates
/// (`GET /ws?tournament_id=<id>` with `Authorization: Bearer <jwt>`, receiving UTF-8 JSON `WsOpcode::Text` frames).
@MainActor
public final class TournamentLobbyWebSocketClient: ObservableObject {
    @Published public private(set) var isConnected: Bool = false
    public let eventsPublisher = PassthroughSubject<TournamentWsEnvelope, Never>()

    private var urlSession: URLSession?
    private var delegateProxy: WsDelegateProxy?
    private var activeTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var closedByUser = false
    private var targetBaseUrl = ""
    private var targetTournamentId: Int64 = 0
    private var targetJwt = ""
    private var targetInviteCode: String? = nil
    private var reconnectAttempts = 0

    public init() {}

    deinit {
        receiveTask?.cancel()
        pingTask?.cancel()
        reconnectTask?.cancel()
        activeTask?.cancel(with: .goingAway, reason: nil)
        urlSession?.invalidateAndCancel()
    }

    public func connect(baseUrl: String, tournamentId: Int64, authJwt: String, inviteCode: String? = nil) {
        closedByUser = false
        targetBaseUrl = baseUrl
        targetTournamentId = tournamentId
        targetJwt = authJwt
        targetInviteCode = inviteCode
        reconnectAttempts = 0
        openSocket()
    }

    public func disconnect() {
        closedByUser = true
        teardown()
        isConnected = false
    }

    private func teardown() {
        reconnectTask?.cancel()
        reconnectTask = nil
        pingTask?.cancel()
        pingTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        let oldTask = activeTask
        activeTask = nil
        oldTask?.cancel(with: .normalClosure, reason: nil)
        let oldSession = urlSession
        urlSession = nil
        delegateProxy = nil
        oldSession?.invalidateAndCancel()
    }

    private func openSocket() {
        teardown()
        guard !closedByUser, targetTournamentId > 0, !targetBaseUrl.isEmpty else { return }
        let urlStr = PokerWebSocketClient.toTournamentWebSocketUrl(
            baseUrl: targetBaseUrl,
            tournamentId: targetTournamentId,
            inviteCode: targetInviteCode
        )
        guard let url = URL(string: urlStr) else { return }

        let proxy = WsDelegateProxy(
            onOpen: { [weak self] task in
                Task { @MainActor [weak self] in
                    guard let self, self.activeTask === task, !self.closedByUser else { return }
                    self.reconnectAttempts = 0
                    self.isConnected = true
                    self.startReceiveLoop(on: task)
                    self.startPingLoop(on: task)
                }
            },
            onClose: { [weak self] task, _, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.activeTask === task else { return }
                    self.handleDrop()
                }
            },
            onError: { [weak self] task, error in
                Task { @MainActor [weak self] in
                    guard let self, self.activeTask === task, error != nil else { return }
                    self.handleDrop()
                }
            }
        )

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10.0
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config, delegate: proxy, delegateQueue: nil)
        var req = URLRequest(url: url)
        let appVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
        let appBuild = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
        req.setValue("ios", forHTTPHeaderField: "X-Platform")
        req.setValue("ios", forHTTPHeaderField: "X-App-Platform")
        req.setValue(appVersion, forHTTPHeaderField: "X-App-Version")
        req.setValue(appBuild, forHTTPHeaderField: "X-App-Build")
        req.setValue(InstallDeviceIdentity.installDeviceId(), forHTTPHeaderField: "X-Device-Id")
        req.setValue("AceKicker-iOS/\(appVersion) (\(appBuild))", forHTTPHeaderField: "User-Agent")
        let trimmedJwt = targetJwt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedJwt.isEmpty {
            req.setValue("Bearer \(trimmedJwt)", forHTTPHeaderField: "Authorization")
        }
        let task = session.webSocketTask(with: req)
        self.delegateProxy = proxy
        self.urlSession = session
        self.activeTask = task
        task.resume()
    }

    private func startReceiveLoop(on task: URLSessionWebSocketTask) {
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard let self, !Task.isCancelled, self.activeTask === task else { break }
                    if case let .string(text) = message, let env = TournamentWsEnvelope.parse(jsonText: text) {
                        self.eventsPublisher.send(env)
                    }
                } catch {
                    guard let self, !Task.isCancelled else { break }
                    if self.activeTask === task {
                        self.handleDrop()
                    }
                    break
                }
            }
        }
    }

    private func startPingLoop(on task: URLSessionWebSocketTask) {
        pingTask?.cancel()
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard let self, !Task.isCancelled, self.activeTask === task, !self.closedByUser else { break }
                task.sendPing { [weak self] error in
                    guard error != nil else { return }
                    Task { @MainActor [weak self] in
                        guard let self, self.activeTask === task, !self.closedByUser else { return }
                        self.handleDrop()
                    }
                }
            }
        }
    }

    private func handleDrop() {
        teardown()
        isConnected = false
        guard !closedByUser else { return }
        let attempt = reconnectAttempts
        reconnectAttempts += 1
        let baseDelaySec = min(8.0, pow(2.0, Double(min(attempt, 3))))
        let delaySec = baseDelaySec + Double.random(in: 0...(baseDelaySec * 0.25))
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delaySec * 1_000_000_000))
            guard let self, !Task.isCancelled, !self.closedByUser else { return }
            self.openSocket()
        }
    }
}
