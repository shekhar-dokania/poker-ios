import ClubPokerCore
import UIKit
import UserNotifications
#if canImport(ActivityKit)
import ActivityKit
#endif

@MainActor
final class PushNotificationCoordinator: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, ObservableObject {
    static let shared = PushNotificationCoordinator()

    @Published private(set) var deviceTokenHex: String?
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var lastRegistrationError: String?
    @Published private(set) var lastSyncedAt: Date?
    @Published private(set) var lastSyncError: String?

    var onNotificationTap: ((NotificationDeepLinkTarget) -> Void)? {
        didSet {
            if let onNotificationTap, let pending = pendingTapTarget {
                let pendingId = pendingTapNotificationId
                pendingTapTarget = nil
                pendingTapNotificationId = nil
                if let pendingId {
                    onNotificationTappedId?(pendingId)
                }
                onNotificationTap(pending)
            }
        }
    }
    var onNotificationTappedId: ((Int64) -> Void)? {
        didSet {
            if let onNotificationTappedId, let pendingId = pendingNotificationIdOnly {
                pendingNotificationIdOnly = nil
                onNotificationTappedId(pendingId)
            }
        }
    }
    private var pendingTapTarget: NotificationDeepLinkTarget?
    private var pendingTapNotificationId: Int64?
    private var pendingNotificationIdOnly: Int64?
    private weak var boundApi: PokerApiClient?
    private var currentSession: UserSession?
    private var lastSyncedTokenKey: String?
    private var isSyncing: Bool = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = Self.shared
        return true
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        .portrait
    }

    func requestPermissionAndSync(
        api: PokerApiClient,
        session: UserSession,
        forceResync: Bool = false
    ) {
        boundApi = api
        currentSession = session
        UNUserNotificationCenter.current().delegate = Self.shared
        guard session.isSignedIn, session.ageVerified, !session.accessToken.isEmpty else { return }

        if forceResync {
            lastSyncedTokenKey = nil
        }

        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            Self.shared.authorizationStatus = settings.authorizationStatus
            switch settings.authorizationStatus {
            case .notDetermined:
                do {
                    let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
                    let updated = await center.notificationSettings()
                    Self.shared.authorizationStatus = updated.authorizationStatus
                    if granted {
                        Self.shared.lastRegistrationError = nil
                        UIApplication.shared.registerForRemoteNotifications()
                    }
                } catch {
                    let updated = await center.notificationSettings()
                    Self.shared.authorizationStatus = updated.authorizationStatus
                    Self.shared.lastRegistrationError = error.localizedDescription
                }
            case .authorized, .provisional, .ephemeral:
                UIApplication.shared.registerForRemoteNotifications()
            case .denied:
                break
            @unknown default:
                break
            }
        }
        syncCachedTokenIfNeeded(force: forceResync)
    }

    func unregisterIfSignedOut(api: PokerApiClient, serverUrl: String, accessToken: String) {
        let token = (deviceTokenHex ?? UserDefaults.standard.string(forKey: "club_poker.push.last_apns_token"))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        lastSyncedTokenKey = nil
        lastSyncedAt = nil
        lastSyncError = nil
        isSyncing = false
        currentSession = nil
        guard !token.isEmpty, !serverUrl.isEmpty, !accessToken.isEmpty else { return }
        Task {
            _ = await api.unregisterPushToken(serverUrl: serverUrl, token: accessToken, pushToken: token)
        }
    }

    nonisolated func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in
            Self.shared.lastRegistrationError = nil
            Self.shared.deviceTokenHex = hex
            UserDefaults.standard.set(hex, forKey: "club_poker.push.last_apns_token")
            Self.shared.syncCachedTokenIfNeeded(force: false)
        }
    }

    nonisolated func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        let message = error.localizedDescription
        Task { @MainActor in
            Self.shared.lastRegistrationError = message
        }
    }

    static func localTurnAlertIdentifier(tableId: Int64) -> String {
        "ace_kicker_your_turn_\(tableId)"
    }

    func scheduleLocalTurnAlert(
        tableId: Int64,
        tableName: String,
        toCall: Int64,
        remainingSeconds: Int
    ) {
        guard tableId > 0 else { return }
        let identifier = Self.localTurnAlertIdentifier(tableId: tableId)
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                break
            case .denied, .notDetermined:
                return
            @unknown default:
                return
            }
            let copy = formatYourTurnAlertCopy(
                tableName: tableName,
                toCall: toCall,
                remainingSeconds: remainingSeconds
            )
            let content = UNMutableNotificationContent()
            content.title = copy.title
            content.body = copy.body
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            content.userInfo = [
                "kind": "YOUR_TURN",
                "table_id": tableId,
            ]
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.2, repeats: false)
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    func cancelLocalTurnAlert(tableId: Int64) {
        guard tableId > 0 else { return }
        let identifier = Self.localTurnAlertIdentifier(tableId: tableId)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let identifier = notification.request.identifier
        nonisolated(unsafe) let handler = completionHandler
        DispatchQueue.main.async {
            if identifier.hasPrefix("ace_kicker_your_turn_") && UIApplication.shared.applicationState == .active {
                handler([])
            } else {
                handler([.banner, .sound, .badge])
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let kind = (userInfo["kind"] as? String) ?? "GENERAL"
        let clubId = (userInfo["club_id"] as? NSNumber)?.int64Value
            ?? (userInfo["club_id"] as? String).flatMap(Int64.init)
        let tableId = (userInfo["table_id"] as? NSNumber)?.int64Value
            ?? (userInfo["table_id"] as? String).flatMap(Int64.init)
        let tournamentId = (userInfo["tournament_id"] as? NSNumber)?.int64Value
            ?? (userInfo["tournament_id"] as? String).flatMap(Int64.init)
        let notificationId = (userInfo["notification_id"] as? NSNumber)?.int64Value
            ?? (userInfo["notification_id"] as? String).flatMap(Int64.init)
        let target = resolveNotificationDeepLink(kind: kind, clubId: clubId, tableId: tableId, tournamentId: tournamentId)
        nonisolated(unsafe) let handler = completionHandler
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                Self.shared.deliverOrQueueNotificationTap(target, notificationId: notificationId)
            }
            handler()
        }
    }

    private func deliverOrQueueNotificationTap(_ target: NotificationDeepLinkTarget, notificationId: Int64?) {
        if let notificationId, notificationId > 0 {
            if let idHandler = onNotificationTappedId {
                idHandler(notificationId)
            } else {
                pendingNotificationIdOnly = notificationId
            }
        }
        if let handler = onNotificationTap {
            handler(target)
        } else {
            pendingTapTarget = target
            pendingTapNotificationId = notificationId
        }
    }

    private func syncCachedTokenIfNeeded(force: Bool = false) {
        guard !isSyncing,
              let api = boundApi,
              let session = currentSession,
              session.isSignedIn,
              session.ageVerified,
              !session.accessToken.isEmpty,
              let token = (deviceTokenHex ?? UserDefaults.standard.string(forKey: "club_poker.push.last_apns_token")),
              !token.isEmpty
        else { return }

        let key = "\(session.userId)|\(session.serverUrl)|\(token)"
        guard force || key != lastSyncedTokenKey else { return }
        isSyncing = true

        #if DEBUG
        let env = "sandbox"
        #else
        let env = "production"
        #endif

        Task {
            defer { self.isSyncing = false }
            let res = await api.registerPushToken(
                serverUrl: session.serverUrl,
                token: session.accessToken,
                req: PushTokenRequest(platform: "ios", token: token, apnsEnvironment: env)
            )
            switch res {
            case .success:
                self.lastSyncedTokenKey = key
                self.lastSyncedAt = Date()
                self.lastSyncError = nil
            case let .failure(err):
                self.lastSyncedTokenKey = nil
                self.lastSyncError = err.localizedDescription
            }
        }
    }
}

#if canImport(ActivityKit)
@MainActor
final class PokerLiveActivityManager {
    static let shared = PokerLiveActivityManager()

    private struct LastSnapshot: Equatable {
        let isHeroTurn: Bool
        let promptText: String
        let potChips: Int64
        let heroStack: Int64
        let handNumber: Int64
        let deadlineBucket: Int?
        let holeCards: [String]
        let holeCardCount: Int
        let boardCards: [String]
        let isDoubleBoard: Bool
        let fourColorDeck: Bool
    }

    private var activeByTableId: [Int64: Activity<PokerTurnActivityAttributes>] = [:]
    private var lastSnapshotByTableId: [Int64: LastSnapshot] = [:]

    func upsertTableActivity(
        tableId: Int64,
        tableName: String,
        blindsLabel: String,
        isHeroTurn: Bool,
        toCall: Int64,
        potChips: Int64,
        heroStack: Int64,
        remainingSeconds: Int,
        handNumber: Int64,
        isPaused: Bool,
        holeCards: [String] = [],
        holeCardCount: Int = 0,
        boardCards: [String] = [],
        isDoubleBoard: Bool = false,
        fourColorDeck: Bool = true
    ) {
        guard tableId > 0, ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let safeTitle = tableName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Ace Kicker Table"
            : tableName.trimmingCharacters(in: .whitespacesAndNewlines)
        let promptText: String
        if isPaused {
            promptText = "Table paused"
        } else if isHeroTurn {
            promptText = toCall > 0 ? "Call \(toCall)" : "Check or Bet"
        } else {
            promptText = "Waiting for action"
        }

        let turnDeadline: Date? = (isHeroTurn && !isPaused && remainingSeconds > 0)
            ? Date().addingTimeInterval(TimeInterval(remainingSeconds))
            : nil
        let deadlineBucket = turnDeadline.map { Int(($0.timeIntervalSince1970 / 3.0).rounded()) }
        let safeHole = Array(holeCards.prefix(4))
        let safeBoard = Array(boardCards.prefix(5))
        let snapshot = LastSnapshot(
            isHeroTurn: isHeroTurn && !isPaused,
            promptText: promptText,
            potChips: max(0, potChips),
            heroStack: max(0, heroStack),
            handNumber: max(0, handNumber),
            deadlineBucket: deadlineBucket,
            holeCards: safeHole,
            holeCardCount: max(0, min(4, holeCardCount)),
            boardCards: safeBoard,
            isDoubleBoard: isDoubleBoard,
            fourColorDeck: fourColorDeck
        )

        if lastSnapshotByTableId[tableId] == snapshot, activeByTableId[tableId] != nil {
            return
        }

        let state = PokerTurnActivityAttributes.ContentState(
            isHeroTurn: snapshot.isHeroTurn,
            promptText: snapshot.promptText,
            potChips: snapshot.potChips,
            heroStack: snapshot.heroStack,
            turnDeadline: turnDeadline,
            handNumber: snapshot.handNumber,
            holeCards: snapshot.holeCards,
            holeCardCount: snapshot.holeCardCount,
            boardCards: snapshot.boardCards,
            isDoubleBoard: snapshot.isDoubleBoard,
            fourColorDeck: snapshot.fourColorDeck
        )
        let content = ActivityContent(state: state, staleDate: turnDeadline?.addingTimeInterval(10))

        if let existing = activeByTableId[tableId]
            ?? Activity<PokerTurnActivityAttributes>.activities.first(where: { $0.attributes.tableId == tableId })
        {
            activeByTableId[tableId] = existing
            lastSnapshotByTableId[tableId] = snapshot
            Task {
                await existing.update(content)
            }
            return
        }

        let attributes = PokerTurnActivityAttributes(
            tableId: tableId,
            tableName: safeTitle,
            blindsLabel: blindsLabel
        )
        do {
            let activity = try Activity<PokerTurnActivityAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            activeByTableId[tableId] = activity
            lastSnapshotByTableId[tableId] = snapshot
        } catch {
            // Live Activity request requires foreground visibility or user-enabled permission; fail softly.
        }
    }

    func endTableActivity(tableId: Int64) {
        lastSnapshotByTableId.removeValue(forKey: tableId)
        let matching = Activity<PokerTurnActivityAttributes>.activities.filter { $0.attributes.tableId == tableId }
        activeByTableId.removeValue(forKey: tableId)
        guard !matching.isEmpty else { return }
        Task {
            for activity in matching {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    func endAllTableActivities() {
        lastSnapshotByTableId.removeAll()
        activeByTableId.removeAll()
        let all = Activity<PokerTurnActivityAttributes>.activities
        guard !all.isEmpty else { return }
        Task {
            for activity in all {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
#endif
