import Foundation

public let HAND_HISTORY_PAGE_SIZE = 50

public func hasMoreHandHistoryPages(returnedCount: Int, pageSize: Int = HAND_HISTORY_PAGE_SIZE) -> Bool {
    returnedCount >= pageSize
}

public func formatLobbyWalletLabel(_ walletCenti: Int64?) -> String {
    guard let walletCenti else { return "Hosting Credits ›" }
    return "\(formatCredits(walletCenti)) Credits • Runway ›"
}

public enum LobbyValidationError: Error, LocalizedError, Equatable, Sendable {
    case empty
    case tooLong
    case nonAlphanumeric

    public var errorDescription: String? {
        switch self {
        case .empty:
            return "Enter a room code or table ID"
        case .tooLong:
            return "Room code or table ID must be at most \(LobbyInputValidator.maxCodeOrIdLength) characters"
        case .nonAlphanumeric:
            return "Room code or table ID must be alphanumeric (A–Z, 0–9)"
        }
    }
}

public enum LobbyInputValidator {
    public static let maxCodeOrIdLength = 20

    public static func sanitizeRoomOrTableId(_ raw: String) -> String {
        let filtered = raw.uppercased().unicodeScalars.filter { scalar in
            let v = scalar.value
            return (v >= 65 && v <= 90) || (v >= 48 && v <= 57)
        }
        return String(String.UnicodeScalarView(filtered).prefix(maxCodeOrIdLength))
    }

    public static func validateRoomOrTableId(_ raw: String) -> Result<String, LobbyValidationError> {
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if code.isEmpty {
            return .failure(.empty)
        }
        if code.count > maxCodeOrIdLength {
            return .failure(.tooLong)
        }
        let isAlphanumeric = code.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            return (v >= 65 && v <= 90) || (v >= 48 && v <= 57)
        }
        if !isAlphanumeric {
            return .failure(.nonAlphanumeric)
        }
        return .success(code)
    }
}
