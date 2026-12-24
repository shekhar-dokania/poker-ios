import CryptoKit
import Foundation
import Security

public struct UserSession: Sendable, Equatable {
    public var serverUrl: String
    public var accessToken: String
    public var userId: Int64
    public var displayName: String
    public var ageVerified: Bool
    public var avatarId: String?
    public var refreshToken: String?
    public var expiresAtSecs: Int64?
    public var refreshExpiresAtSecs: Int64?
    public var sessionId: String?
    public var provider: String?

    public var isSignedIn: Bool {
        !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && userId > 0
    }

    public init(
        serverUrl: String = ServerEnvironment.defaultServerUrl,
        accessToken: String = "",
        userId: Int64 = 0,
        displayName: String = "",
        ageVerified: Bool = false,
        avatarId: String? = nil,
        refreshToken: String? = nil,
        expiresAtSecs: Int64? = nil,
        refreshExpiresAtSecs: Int64? = nil,
        sessionId: String? = nil,
        provider: String? = nil
    ) {
        self.serverUrl = serverUrl
        self.accessToken = accessToken
        self.userId = userId
        self.displayName = displayName
        self.ageVerified = ageVerified
        self.avatarId = avatarId
        self.refreshToken = refreshToken
        self.expiresAtSecs = expiresAtSecs
        self.refreshExpiresAtSecs = refreshExpiresAtSecs
        self.sessionId = sessionId
        self.provider = provider
    }
}

public struct StoredTokenBundle: Sendable, Equatable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAtSecs: Int64?
    public var refreshExpiresAtSecs: Int64?
    public var sessionId: String?

    public init(
        accessToken: String,
        refreshToken: String? = nil,
        expiresAtSecs: Int64? = nil,
        refreshExpiresAtSecs: Int64? = nil,
        sessionId: String? = nil
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAtSecs = expiresAtSecs
        self.refreshExpiresAtSecs = refreshExpiresAtSecs
        self.sessionId = sessionId
    }
}

public protocol TokenStorage: Sendable {
    func loadTokens(scopeKey: String) -> StoredTokenBundle?
    func saveTokens(_ bundle: StoredTokenBundle, scopeKey: String)
    func deleteTokens(scopeKey: String)
}

public final class KeychainTokenStorage: TokenStorage, @unchecked Sendable {
    public let service: String

    public init(service: String = "com.example.clubpoker.tokens") {
        self.service = service
    }

    public func loadTokens(scopeKey: String) -> StoredTokenBundle? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: scopeKey,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let text = String(data: data, encoding: .utf8),
              let obj = try? MiniJson.parseObject(text)
        else {
            return nil
        }
        return StoredTokenBundle(
            accessToken: obj.optString("access_token") ?? "",
            refreshToken: obj.optString("refresh_token"),
            expiresAtSecs: obj.optInt64("expires_at_secs"),
            refreshExpiresAtSecs: obj.optInt64("refresh_expires_at_secs"),
            sessionId: obj.optString("session_id")
        )
    }

    public func saveTokens(_ bundle: StoredTokenBundle, scopeKey: String) {
        var pairs: [(String, MiniJsonValue)] = [
            ("access_token", .string(bundle.accessToken)),
        ]
        if let rt = bundle.refreshToken, !rt.isEmpty {
            pairs.append(("refresh_token", .string(rt)))
        }
        if let exp = bundle.expiresAtSecs {
            pairs.append(("expires_at_secs", .int(exp)))
        }
        if let rexp = bundle.refreshExpiresAtSecs {
            pairs.append(("refresh_expires_at_secs", .int(rexp)))
        }
        if let sid = bundle.sessionId, !sid.isEmpty {
            pairs.append(("session_id", .string(sid)))
        }
        let encoded = Data(MiniJson.stringifyObject(pairs).utf8)

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: scopeKey,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: encoded,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]

        let status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = encoded
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            if addStatus == errSecDuplicateItem {
                SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
            }
        }
    }

    public func deleteTokens(scopeKey: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: scopeKey,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

public final class InMemoryTokenStorage: TokenStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: StoredTokenBundle] = [:]

    public init() {}

    public func loadTokens(scopeKey: String) -> StoredTokenBundle? {
        lock.lock()
        defer { lock.unlock() }
        return storage[scopeKey]
    }

    public func saveTokens(_ bundle: StoredTokenBundle, scopeKey: String) {
        lock.lock()
        defer { lock.unlock() }
        storage[scopeKey] = bundle
    }

    public func deleteTokens(scopeKey: String) {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: scopeKey)
    }
}

public struct ActiveTableSession: Sendable, Equatable {
    public let tableIdOrCode: String
    public let roomCode: String?
    public let tableName: String?
    public let numericTableId: Int64?
    public let savedAtMs: Int64

    public init(
        tableIdOrCode: String,
        roomCode: String? = nil,
        tableName: String? = nil,
        numericTableId: Int64? = nil,
        savedAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.tableIdOrCode = tableIdOrCode
        self.roomCode = roomCode
        self.tableName = tableName
        self.numericTableId = numericTableId
        self.savedAtMs = savedAtMs
    }
}

public final class SessionStore: @unchecked Sendable {
    public static let activeTableTtlMs: Int64 = 24 * 60 * 60 * 1000

    private enum Keys {
        static let serverUrl = "club_poker.server_url"
        static let token = "club_poker.access_token"
        static let userId = "club_poker.user_id"
        static let displayName = "club_poker.display_name"
        static let ageVerified = "club_poker.age_verified"
        static let avatarId = "club_poker.avatar_id"
        static let provider = "club_poker.provider"
        static let keychainSuiteId = "club_poker.keychain_suite_id"
        static let recentCodes = "club_poker.recent_codes"
        static let savedClubs = "club_poker.saved_clubs"
        static let recentTables = "club_poker.recent_tables"
        static let activeTable = "club_poker.active_table"
    }

    private let lock = NSLock()
    private let defaults: UserDefaults
    private let tokenStorage: any TokenStorage
    private var _generation: UInt64 = 0
    private var cachedSession: UserSession?
    private var codesCache: [String: [String]] = [:]
    private var clubsCache: [String: [ClubSummary]] = [:]
    private var tablesCache: [String: [RecentTableEntry]] = [:]

    public var currentGeneration: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return _generation
    }

    public init(defaults: UserDefaults = .standard, tokenStorage: (any TokenStorage)? = nil) {
        self.defaults = defaults
        if let tokenStorage {
            self.tokenStorage = tokenStorage
        } else if defaults === UserDefaults.standard {
            self.tokenStorage = KeychainTokenStorage()
        } else {
            let suiteId: String
            if let existing = defaults.string(forKey: Keys.keychainSuiteId), !existing.isEmpty {
                suiteId = existing
            } else {
                suiteId = UUID().uuidString
                defaults.set(suiteId, forKey: Keys.keychainSuiteId)
            }
            self.tokenStorage = KeychainTokenStorage(service: "com.example.clubpoker.tokens.\(suiteId)")
        }
    }

    private func activeServerUrlLocked() -> String {
        loadLocked().serverUrl
    }

    public func serverScopeKey(_ serverUrl: String) -> String {
        let normRaw = ServerEnvironment.normalizeKey(serverUrl)
        let norm = normRaw.isEmpty ? ServerEnvironment.normalizeKey(ServerEnvironment.defaultServerUrl) : normRaw
        let digest = SHA256.hash(data: Data(norm.utf8))
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    private func scopedKey(_ baseKey: String, serverUrl: String, userId: Int64? = nil) -> String {
        let uid = userId ?? loadLocked().userId
        return "\(baseKey)_\(serverScopeKey(serverUrl))_u\(uid)"
    }

    public func load() -> UserSession {
        lock.lock()
        defer { lock.unlock() }
        return loadLocked()
    }

    private func loadLocked() -> UserSession {
        if let cachedSession { return cachedSession }
        let serverUrl = ServerEnvironment.resolveAllowedServerUrl(defaults.string(forKey: Keys.serverUrl))
        let scope = serverScopeKey(serverUrl)

        // One-time migration of legacy plain UserDefaults access token into Keychain
        if let legacyToken = defaults.string(forKey: Keys.token) {
            let cleanLegacy = legacyToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanLegacy.isEmpty && tokenStorage.loadTokens(scopeKey: scope) == nil {
                tokenStorage.saveTokens(StoredTokenBundle(accessToken: cleanLegacy), scopeKey: scope)
            }
            defaults.removeObject(forKey: Keys.token)
        }

        let tokens = tokenStorage.loadTokens(scopeKey: scope)
        let avatarRaw = defaults.string(forKey: Keys.avatarId)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let providerRaw = defaults.string(forKey: Keys.provider)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawDisplayName = defaults.string(forKey: Keys.displayName) ?? ""
        let loaded = UserSession(
            serverUrl: serverUrl,
            accessToken: tokens?.accessToken ?? "",
            userId: defaults.object(forKey: Keys.userId) as? Int64 ?? Int64(defaults.integer(forKey: Keys.userId)),
            displayName: rawDisplayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : formatPlayerDisplayName(rawDisplayName),
            ageVerified: defaults.bool(forKey: Keys.ageVerified),
            avatarId: (avatarRaw?.isEmpty == false) ? avatarRaw : nil,
            refreshToken: tokens?.refreshToken,
            expiresAtSecs: tokens?.expiresAtSecs,
            refreshExpiresAtSecs: tokens?.refreshExpiresAtSecs,
            sessionId: tokens?.sessionId,
            provider: (providerRaw?.isEmpty == false) ? providerRaw : nil
        )
        cachedSession = loaded
        return loaded
    }

    public func save(_ session: UserSession) {
        lock.lock()
        defer { lock.unlock() }
        saveLocked(session)
    }

    @discardableResult
    public func save(_ session: UserSession, ifGenerationEquals expectedGeneration: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard _generation == expectedGeneration else { return false }
        saveLocked(session)
        return true
    }

    private func saveLocked(_ session: UserSession) {
        _generation &+= 1
        let cleanUrl = ServerEnvironment.resolveAllowedServerUrl(session.serverUrl)

        let cleanAvatar = session.avatarId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedAvatar = (cleanAvatar?.isEmpty == false) ? cleanAvatar : nil

        let cleanRefresh = session.refreshToken?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedRefresh = (cleanRefresh?.isEmpty == false) ? cleanRefresh : nil

        let cleanSessionId = session.sessionId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedSessionId = (cleanSessionId?.isEmpty == false) ? cleanSessionId : nil

        let cleanProvider = session.provider?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedProvider = (cleanProvider?.isEmpty == false) ? cleanProvider : nil

        var normalized = session
        normalized.serverUrl = cleanUrl
        let cleanDisplay = session.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.displayName = cleanDisplay.isEmpty ? "" : formatPlayerDisplayName(cleanDisplay)
        normalized.avatarId = normalizedAvatar
        normalized.refreshToken = normalizedRefresh
        normalized.sessionId = normalizedSessionId
        normalized.provider = normalizedProvider
        cachedSession = normalized

        let scope = serverScopeKey(cleanUrl)
        if !normalized.accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || normalizedRefresh != nil {
            tokenStorage.saveTokens(
                StoredTokenBundle(
                    accessToken: normalized.accessToken,
                    refreshToken: normalizedRefresh,
                    expiresAtSecs: normalized.expiresAtSecs,
                    refreshExpiresAtSecs: normalized.refreshExpiresAtSecs,
                    sessionId: normalizedSessionId
                ),
                scopeKey: scope
            )
        } else {
            tokenStorage.deleteTokens(scopeKey: scope)
        }

        // Never keep sensitive tokens in plain UserDefaults
        defaults.removeObject(forKey: Keys.token)
        defaults.set(normalized.serverUrl, forKey: Keys.serverUrl)
        defaults.set(normalized.userId, forKey: Keys.userId)
        defaults.set(normalized.displayName, forKey: Keys.displayName)
        defaults.set(normalized.ageVerified, forKey: Keys.ageVerified)
        if let normalizedAvatar {
            defaults.set(normalizedAvatar, forKey: Keys.avatarId)
        } else {
            defaults.removeObject(forKey: Keys.avatarId)
        }
        if let normalizedProvider {
            defaults.set(normalizedProvider, forKey: Keys.provider)
        } else {
            defaults.removeObject(forKey: Keys.provider)
        }
    }

    public func saveServerUrl(_ url: String) {
        #if DEBUG || CLUBPOKER_SANDBOX_BUILD
        lock.lock()
        defer { lock.unlock() }
        var clean = url.trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasSuffix("/") { clean.removeLast() }
        guard !clean.isEmpty else { return }
        _generation &+= 1
        var current = loadLocked()
        current.serverUrl = clean
        cachedSession = current
        defaults.set(clean, forKey: Keys.serverUrl)
        #endif
    }

    public func markAgeVerified() {
        lock.lock()
        defer { lock.unlock() }
        var current = loadLocked()
        current.ageVerified = true
        cachedSession = current
        defaults.set(true, forKey: Keys.ageVerified)
    }

    public func saveAvatarId(_ avatarId: String?) {
        lock.lock()
        defer { lock.unlock() }
        let trimmed = avatarId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = (trimmed?.isEmpty == false) ? trimmed : nil
        var current = loadLocked()
        current.avatarId = clean
        cachedSession = current
        if let clean {
            defaults.set(clean, forKey: Keys.avatarId)
        } else {
            defaults.removeObject(forKey: Keys.avatarId)
        }
    }

    public func saveProfile(displayName: String, avatarId: String?) {
        lock.lock()
        defer { lock.unlock() }
        var current = loadLocked()
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty {
            let formattedName = formatPlayerDisplayName(trimmedName)
            current.displayName = formattedName
            defaults.set(formattedName, forKey: Keys.displayName)
        }
        let trimmedAvatar = avatarId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAvatar = (trimmedAvatar?.isEmpty == false) ? trimmedAvatar : nil
        current.avatarId = cleanAvatar
        cachedSession = current
        if let cleanAvatar {
            defaults.set(cleanAvatar, forKey: Keys.avatarId)
        } else {
            defaults.removeObject(forKey: Keys.avatarId)
        }
    }

    public func clearAuth() {
        lock.lock()
        defer { lock.unlock() }
        clearAuthLocked()
    }

    @discardableResult
    public func clearAuth(ifGenerationEquals expectedGeneration: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard _generation == expectedGeneration else { return false }
        clearAuthLocked()
        return true
    }

    private func clearAuthLocked() {
        _generation &+= 1
        var current = loadLocked()
        let scope = serverScopeKey(current.serverUrl)
        tokenStorage.deleteTokens(scopeKey: scope)

        let clubsKey = scopedKey(Keys.savedClubs, serverUrl: current.serverUrl, userId: current.userId)
        let activeTableKey = scopedKey(Keys.activeTable, serverUrl: current.serverUrl, userId: current.userId)
        clubsCache[clubsKey] = []
        current.accessToken = ""
        current.userId = 0
        current.displayName = ""
        current.ageVerified = false
        current.avatarId = nil
        current.refreshToken = nil
        current.expiresAtSecs = nil
        current.refreshExpiresAtSecs = nil
        current.sessionId = nil
        current.provider = nil
        cachedSession = current

        defaults.removeObject(forKey: Keys.token)
        defaults.removeObject(forKey: Keys.userId)
        defaults.removeObject(forKey: Keys.displayName)
        defaults.removeObject(forKey: Keys.ageVerified)
        defaults.removeObject(forKey: Keys.avatarId)
        defaults.removeObject(forKey: Keys.provider)
        defaults.removeObject(forKey: clubsKey)
        defaults.removeObject(forKey: activeTableKey)
        defaults.removeObject(forKey: Keys.savedClubs)
        defaults.removeObject(forKey: "\(Keys.savedClubs)_\(scope)")
        defaults.removeObject(forKey: "\(Keys.recentTables)_\(scope)")
        defaults.removeObject(forKey: "\(Keys.recentCodes)_\(scope)")
    }

    // MARK: - Server-Scoped Recent Room Codes

    public func recentRoomCodes(serverUrl: String? = nil) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return recentRoomCodesLocked(serverUrl: serverUrl)
    }

    private func recentRoomCodesLocked(serverUrl: String? = nil) -> [String] {
        let url = serverUrl ?? activeServerUrlLocked()
        let key = scopedKey(Keys.recentCodes, serverUrl: url)
        if let cached = codesCache[key] { return cached }
        let raw = defaults.string(forKey: key) ?? ""
        let parsed = raw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        codesCache[key] = parsed
        return parsed
    }

    public func addRecentRoomCode(_ code: String, serverUrl: String? = nil) {
        lock.lock()
        defer { lock.unlock() }
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !clean.isEmpty else { return }
        let url = serverUrl ?? activeServerUrlLocked()
        let key = scopedKey(Keys.recentCodes, serverUrl: url)
        let updated = Array(([clean] + recentRoomCodesLocked(serverUrl: url).filter { $0 != clean }).prefix(6))
        codesCache[key] = updated
        defaults.set(updated.joined(separator: ","), forKey: key)
    }

    // MARK: - Server-Scoped Saved Clubs

    public func savedClubs(serverUrl: String? = nil) -> [ClubSummary] {
        lock.lock()
        defer { lock.unlock() }
        return savedClubsLocked(serverUrl: serverUrl)
    }

    private func savedClubsLocked(serverUrl: String? = nil) -> [ClubSummary] {
        let url = serverUrl ?? activeServerUrlLocked()
        let key = scopedKey(Keys.savedClubs, serverUrl: url)
        if let cached = clubsCache[key] { return cached }
        let raw = (defaults.string(forKey: key) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed: [ClubSummary]
        if raw.isEmpty {
            parsed = []
        } else if let arr = try? MiniJson.parseArray(raw) {
            parsed = arr.compactMap { item in
                guard let obj = item.objectValue, let clubId = obj.optInt64("club_id") else { return nil }
                return ClubSummary(
                    clubId: clubId,
                    name: obj.optString("name") ?? "Club",
                    ownerId: obj.optInt64("owner_id") ?? 0,
                    role: obj.optString("role") ?? "Member",
                    nickname: formatPlayerDisplayName(obj.optString("nickname") ?? ""),
                    status: obj.optString("status") ?? "Active"
                )
            }
        } else {
            parsed = []
        }
        clubsCache[key] = parsed
        return parsed
    }

    public func addSavedClub(_ club: ClubSummary, serverUrl: String? = nil) {
        lock.lock()
        defer { lock.unlock() }
        let url = serverUrl ?? activeServerUrlLocked()
        let updated = Array(([club] + savedClubsLocked(serverUrl: url).filter { $0.clubId != club.clubId }).prefix(20))
        persistSavedClubsLocked(updated, serverUrl: url)
    }

    public func replaceSavedClubs(_ clubs: [ClubSummary], serverUrl: String? = nil) {
        lock.lock()
        defer { lock.unlock() }
        let url = serverUrl ?? activeServerUrlLocked()
        persistSavedClubsLocked(Array(clubs.prefix(20)), serverUrl: url)
    }

    public func removeSavedClub(clubId: Int64, serverUrl: String? = nil) {
        lock.lock()
        defer { lock.unlock() }
        let url = serverUrl ?? activeServerUrlLocked()
        let updated = savedClubsLocked(serverUrl: url).filter { $0.clubId != clubId }
        persistSavedClubsLocked(updated, serverUrl: url)
    }

    private func persistSavedClubsLocked(_ clubs: [ClubSummary], serverUrl: String) {
        let key = scopedKey(Keys.savedClubs, serverUrl: serverUrl)
        clubsCache[key] = clubs
        let jsonArray: [MiniJsonValue] = clubs.map { c in
            .object([
                "club_id": .int(c.clubId),
                "name": .string(c.name),
                "owner_id": .int(c.ownerId),
                "role": .string(c.role),
                "nickname": .string(c.nickname),
                "status": .string(c.status),
            ])
        }
        defaults.set(MiniJson.stringify(.array(jsonArray)), forKey: key)
    }

    // MARK: - Server-Scoped Recent Tables

    public func recentTableIds(serverUrl: String? = nil) -> [RecentTableEntry] {
        lock.lock()
        defer { lock.unlock() }
        return recentTableIdsLocked(serverUrl: serverUrl)
    }

    private func recentTableIdsLocked(serverUrl: String? = nil) -> [RecentTableEntry] {
        let url = serverUrl ?? activeServerUrlLocked()
        let key = scopedKey(Keys.recentTables, serverUrl: url)
        if let cached = tablesCache[key] { return cached }
        let raw = (defaults.string(forKey: key) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed: [RecentTableEntry]
        if raw.isEmpty {
            parsed = []
        } else if let arr = try? MiniJson.parseArray(raw) {
            parsed = arr.compactMap { item in
                guard let obj = item.objectValue,
                      let id = obj.optString("id")?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !id.isEmpty
                else { return nil }
                let labelRaw = obj.optString("label")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let label = labelRaw.isEmpty ? id : labelRaw
                let tableId = obj.optInt64("table_id")
                return RecentTableEntry(tableIdOrCode: id, label: label, tableId: tableId)
            }
        } else {
            parsed = []
        }
        tablesCache[key] = parsed
        return parsed
    }

    public func addRecentTableId(
        _ tableIdOrCode: String,
        label: String,
        tableId: Int64? = nil,
        serverUrl: String? = nil
    ) {
        lock.lock()
        defer { lock.unlock() }
        let cleanId = tableIdOrCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        let url = serverUrl ?? activeServerUrlLocked()
        let key = scopedKey(Keys.recentTables, serverUrl: url)
        let existingList = recentTableIdsLocked(serverUrl: url)
        let existingMatch = existingList.first {
            $0.tableIdOrCode.caseInsensitiveCompare(cleanId) == .orderedSame
        }
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLabel = trimmedLabel.isEmpty ? cleanId : trimmedLabel
        let resolvedTableId = tableId ?? existingMatch?.tableId
        let entry = RecentTableEntry(
            tableIdOrCode: cleanId,
            label: cleanLabel,
            tableId: resolvedTableId
        )
        let updated = Array(([entry] + existingList.filter {
            $0.tableIdOrCode.caseInsensitiveCompare(cleanId) != .orderedSame
        }).prefix(10))
        tablesCache[key] = updated

        let jsonArray: [MiniJsonValue] = updated.map { e in
            var dict: [String: MiniJsonValue] = [
                "id": .string(e.tableIdOrCode),
                "label": .string(e.label),
            ]
            if let tid = e.tableId {
                dict["table_id"] = .int(tid)
            }
            return .object(dict)
        }
        defaults.set(MiniJson.stringify(.array(jsonArray)), forKey: key)
    }

    // MARK: - Server & User Scoped Active Table Session

    public func saveActiveTable(_ entry: ActiveTableSession, serverUrl: String? = nil) {
        lock.lock()
        defer { lock.unlock() }
        let current = loadLocked()
        guard current.userId > 0 else { return }
        let cleanId = entry.tableIdOrCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        let url = serverUrl ?? current.serverUrl
        let key = scopedKey(Keys.activeTable, serverUrl: url, userId: current.userId)

        let cleanRoomCode = entry.roomCode?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedRoomCode = (cleanRoomCode?.isEmpty == false) ? cleanRoomCode : nil
        let cleanName = entry.tableName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedName = (cleanName?.isEmpty == false) ? cleanName : nil

        var dict: [String: MiniJsonValue] = [
            "id": .string(cleanId),
            "saved_at_ms": .int(entry.savedAtMs),
        ]
        if let normalizedRoomCode {
            dict["room_code"] = .string(normalizedRoomCode)
        }
        if let normalizedName {
            dict["name"] = .string(normalizedName)
        }
        if let numericId = entry.numericTableId {
            dict["table_id"] = .int(numericId)
        }
        defaults.set(MiniJson.stringify(.object(dict)), forKey: key)
    }

    public func loadActiveTable(
        serverUrl: String? = nil,
        nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) -> ActiveTableSession? {
        lock.lock()
        defer { lock.unlock() }
        let current = loadLocked()
        guard current.userId > 0 else { return nil }
        let url = serverUrl ?? current.serverUrl
        let key = scopedKey(Keys.activeTable, serverUrl: url, userId: current.userId)
        guard let raw = defaults.string(forKey: key)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let obj = try? MiniJson.parseObject(raw),
              let cleanId = obj.optString("id")?.trimmingCharacters(in: .whitespacesAndNewlines),
              !cleanId.isEmpty,
              let savedAtMs = obj.optInt64("saved_at_ms"),
              savedAtMs > 0
        else {
            defaults.removeObject(forKey: key)
            return nil
        }

        let isExpired: Bool
        if nowMs >= savedAtMs {
            isExpired = (nowMs - savedAtMs) > Self.activeTableTtlMs
        } else {
            isExpired = (savedAtMs - nowMs) > 300_000
        }
        if isExpired {
            defaults.removeObject(forKey: key)
            return nil
        }

        let cleanRoomCode = obj.optString("room_code")?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedRoomCode = (cleanRoomCode?.isEmpty == false) ? cleanRoomCode : nil
        let cleanName = obj.optString("name")?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedName = (cleanName?.isEmpty == false) ? cleanName : nil
        let numericId = obj.optInt64("table_id")

        return ActiveTableSession(
            tableIdOrCode: cleanId,
            roomCode: normalizedRoomCode,
            tableName: normalizedName,
            numericTableId: numericId,
            savedAtMs: savedAtMs
        )
    }

    public func clearActiveTable(serverUrl: String? = nil) {
        lock.lock()
        defer { lock.unlock() }
        let current = loadLocked()
        let url = serverUrl ?? current.serverUrl
        let key = scopedKey(Keys.activeTable, serverUrl: url, userId: current.userId)
        defaults.removeObject(forKey: key)
    }
}

/// Manages a stable, random lowercased UUID install identifier (`X-Device-Id`)
/// persisted in the iOS Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
/// Retained across normal sign-outs and rotated on account deletion (`DELETE /v1/users/me`).
public enum InstallDeviceIdentity {
    private static let service = "com.example.clubpoker.device"
    private static let account = "install_device_id"
    private static let lock = NSLock()
    private static var cachedId: String?

    public static func isValidLowercasedUuid(_ value: String) -> Bool {
        guard value == value.lowercased(), value.count == 36 else { return false }
        return UUID(uuidString: value) != nil
    }

    public static func installDeviceId() -> String {
        lock.lock()
        defer { lock.unlock() }
        if let cachedId, isValidLowercasedUuid(cachedId) {
            return cachedId
        }
        if let stored = loadFromKeychainLocked(), isValidLowercasedUuid(stored) {
            cachedId = stored
            return stored
        }
        let generated = UUID().uuidString.lowercased()
        saveToKeychainLocked(generated)
        cachedId = generated
        return generated
    }

    @discardableResult
    public static func rotateInstallDeviceId() -> String {
        lock.lock()
        defer { lock.unlock() }
        let rotated = UUID().uuidString.lowercased()
        saveToKeychainLocked(rotated)
        cachedId = rotated
        return rotated
    }

    private static func loadFromKeychainLocked() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let text = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased(),
              !text.isEmpty
        else {
            return nil
        }
        return text
    }

    private static func saveToKeychainLocked(_ deviceId: String) {
        let encoded = Data(deviceId.utf8)
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: encoded,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = encoded
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            if addStatus == errSecDuplicateItem {
                SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
            }
        }
    }
}
