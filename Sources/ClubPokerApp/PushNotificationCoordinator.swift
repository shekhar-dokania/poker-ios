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

    var onNotificationTap: ((NotificationDeepLinkTarget) -> Void)?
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

        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let currentStatus = settings.authorizationStatus
            Task { @MainActor in
                Self.shared.authorizationStatus = currentStatus
                switch currentStatus {
                case .notDetermined:
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, err in
                        UNUserNotificationCenter.current().getNotificationSettings { updated in
                            Task { @MainActor in
                                Self.shared.authorizationStatus = updated.authorizationStatus
                                if let err {
                                    Self.shared.lastRegistrationError = err.localizedDescription
                                } else if granted {
                                    Self.shared.lastRegistrationError = nil
                                    UIApplication.shared.registerForRemoteNotifications()
                                }
                            }
                        }
                    }
                case .authorized, .provisional, .ephemeral:
                    UIApplication.shared.registerForRemoteNotifications()
                case .denied:
                    break
                @unknown default:
                    break
                }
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

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        let kind = (userInfo["kind"] as? String) ?? "GENERAL"
        let clubId = (userInfo["club_id"] as? NSNumber)?.int64Value
            ?? (userInfo["club_id"] as? String).flatMap(Int64.init)
        let tableId = (userInfo["table_id"] as? NSNumber)?.int64Value
            ?? (userInfo["table_id"] as? String).flatMap(Int64.init)
        let target = resolveNotificationDeepLink(kind: kind, clubId: clubId, tableId: tableId)
        await MainActor.run {
            Self.shared.onNotificationTap?(target)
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
