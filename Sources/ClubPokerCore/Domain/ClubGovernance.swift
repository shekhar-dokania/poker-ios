import Foundation

public extension ClubSummary {
    var isPending: Bool {
        status.caseInsensitiveCompare("Pending") == .orderedSame
    }

    var isActive: Bool {
        !isPending
    }

    var isOwner: Bool {
        role.caseInsensitiveCompare("Owner") == .orderedSame
    }

    var isManager: Bool {
        role.caseInsensitiveCompare("Manager") == .orderedSame
    }

    var isAdminOrManager: Bool {
        isActive && (isOwner || isManager)
    }
}

/// Extracts an 8-char alphanumeric invite code from a raw code or a shared URL
/// (`.../join/ABCD1234`, `clubpoker://join/ABCD1234?src=...`, `/c/ABCD1234`).
public func extractClubInviteCode(_ raw: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }

    var candidate = trimmed
    if let range = trimmed.range(of: "/join/", options: [.caseInsensitive, .backwards]) {
        candidate = String(trimmed[range.upperBound...])
    } else if let range = trimmed.range(of: "/c/", options: [.caseInsensitive, .backwards]) {
        candidate = String(trimmed[range.upperBound...])
    }

    if let qIdx = candidate.firstIndex(of: "?") {
        candidate = String(candidate[..<qIdx])
    }
    if let hIdx = candidate.firstIndex(of: "#") {
        candidate = String(candidate[..<hIdx])
    }
    candidate = candidate.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

    guard candidate.count == 8,
          candidate.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) })
    else {
        return nil
    }
    return candidate.uppercased()
}
