import ClubPokerCore
import UIKit
import UserNotifications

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
