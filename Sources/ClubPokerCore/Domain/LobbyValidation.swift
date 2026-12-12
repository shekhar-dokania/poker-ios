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
            return "Enter a table link or code"
        case .tooLong:
            return "Table link or code must be at most \(LobbyInputValidator.maxCodeOrIdLength) characters"
        case .nonAlphanumeric:
            return "Table code must be alphanumeric (A–Z, 0–9)"
        }
    }
}

public func sanitizeDisplayTableName(_ label: String) -> String {
    let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
        return "Poker Table"
    }
    let pattern = "^(Table\\s*#?\\d+|\\d+)$"
    if trimmed.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
        return "Poker Table"
    }
    return trimmed
}

public enum LobbyInputValidator {
    public static let maxCodeOrIdLength = 20

    private static func extractTableCodeIfLink(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = trimmed.range(of: "/t/([A-Za-z0-9]+)", options: .regularExpression) {
            let match = String(trimmed[range])
            if let slashIdx = match.lastIndex(of: "/") {
                let code = String(match[match.index(after: slashIdx)...])
                if !code.isEmpty { return code }
            }
        }
        return trimmed
    }

    public static func sanitizeRoomOrTableId(_ raw: String) -> String {
        let source = extractTableCodeIfLink(raw)
        let filtered = source.uppercased().unicodeScalars.filter { scalar in
            let v = scalar.value
            return (v >= 65 && v <= 90) || (v >= 48 && v <= 57)
        }
        return String(String.UnicodeScalarView(filtered).prefix(maxCodeOrIdLength))
    }

    public static func validateRoomOrTableId(_ raw: String) -> Result<String, LobbyValidationError> {
        let code = extractTableCodeIfLink(raw).uppercased()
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
