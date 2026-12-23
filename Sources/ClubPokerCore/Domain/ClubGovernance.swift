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

/// Extracts a tournament invite code from `clubpoker://tourney/<CODE>` or `https://<host>/tourney/<CODE>`.
public func extractTournamentInviteCode(_ raw: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }

    var candidate: String?
    if let range = trimmed.range(of: "clubpoker://tourney/", options: [.caseInsensitive]) {
        candidate = String(trimmed[range.upperBound...])
    } else if let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
    {
        let comps = url.pathComponents.filter { $0 != "/" }
        if comps.count >= 2, comps[comps.count - 2].caseInsensitiveCompare("tourney") == .orderedSame {
            candidate = comps.last
        }
    } else if let range = trimmed.range(of: "/tourney/", options: [.caseInsensitive, .backwards]) {
        candidate = String(trimmed[range.upperBound...])
    }

    guard var code = candidate else { return nil }
    if let qIdx = code.firstIndex(of: "?") {
        code = String(code[..<qIdx])
    }
    if let hIdx = code.firstIndex(of: "#") {
        code = String(code[..<hIdx])
    }
    code = code.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

    guard code.count >= 4, code.count <= 32,
          !code.contains("/"),
          code.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) || $0 == "_" || $0 == "-" })
    else {
        return nil
    }
    return code.uppercased()
}

/// Extracts a table room code or numeric table ID from a shared table link
/// (`clubpoker://t/<CODE>`, `clubpoker://table/<CODE>`, or `https://<host>/t/<CODE>`).
public func extractTableRoomCode(_ raw: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }

    var candidate: String?
    if let range = trimmed.range(of: "clubpoker://t/", options: [.caseInsensitive]) {
        candidate = String(trimmed[range.upperBound...])
    } else if let range = trimmed.range(of: "clubpoker://table/", options: [.caseInsensitive]) {
        candidate = String(trimmed[range.upperBound...])
    } else if let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
    {
        let comps = url.pathComponents.filter { $0 != "/" }
        if comps.count >= 2, comps[comps.count - 2].caseInsensitiveCompare("t") == .orderedSame {
            candidate = comps.last
        }
    } else if let range = trimmed.range(of: "/t/", options: [.caseInsensitive, .backwards]) {
        candidate = String(trimmed[range.upperBound...])
    }

    guard var code = candidate else { return nil }
    if let qIdx = code.firstIndex(of: "?") {
        code = String(code[..<qIdx])
    }
    if let hIdx = code.firstIndex(of: "#") {
        code = String(code[..<hIdx])
    }
    code = code.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

    guard !code.isEmpty,
          !code.contains("/"),
          code.count <= LobbyInputValidator.maxCodeOrIdLength,
          code.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) })
    else {
        return nil
    }
    return code.uppercased()
}

/// Extracts a shared hand replay slug from `clubpoker://h/<slug>` or `https://<host>/h/<slug>`.
public func extractSharedHandSlug(_ raw: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }

    var candidate: String?
    if let range = trimmed.range(of: "clubpoker://h/", options: [.caseInsensitive]) {
        candidate = String(trimmed[range.upperBound...])
    } else if let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
    {
        let comps = url.pathComponents.filter { $0 != "/" }
        if comps.count >= 2, comps[comps.count - 2].caseInsensitiveCompare("h") == .orderedSame {
            candidate = comps.last
        }
    } else if let range = trimmed.range(of: "/h/", options: [.caseInsensitive, .backwards]) {
        candidate = String(trimmed[range.upperBound...])
    }

    guard var slug = candidate else { return nil }
    if let qIdx = slug.firstIndex(of: "?") {
        slug = String(slug[..<qIdx])
    }
    if let hIdx = slug.firstIndex(of: "#") {
        slug = String(slug[..<hIdx])
    }
    slug = slug.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
    guard !slug.isEmpty,
          !slug.contains("/"),
          slug.count <= 64,
          slug.unicodeScalars.allSatisfy({ allowed.contains($0) })
    else {
        return nil
    }
    return slug
}
