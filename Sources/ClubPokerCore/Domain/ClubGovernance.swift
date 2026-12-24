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

/// Strict host allowlist for HTTPS Universal Links.
/// Production builds accept only `acekicker.app` and `api.acekicker.app`.
public let allowedUniversalLinkHosts: Set<String> = {
    #if DEBUG
    return [
        "acekicker.app",
        "api.acekicker.app",
        "staging.acekicker.app",
        "staging-api.acekicker.app",
        "127.0.0.1",
        "localhost",
    ]
    #elseif CLUBPOKER_SANDBOX_BUILD
    return [
        "acekicker.app",
        "api.acekicker.app",
        "staging.acekicker.app",
        "staging-api.acekicker.app",
    ]
    #else
    return [
        "acekicker.app",
        "api.acekicker.app",
    ]
    #endif
}()

private let allowedCustomAppSchemes: Set<String> = ["clubpoker", "acekicker"]

private func isAsciiAlphanumeric(_ scalar: UnicodeScalar) -> Bool {
    (scalar.value >= 0x30 && scalar.value <= 0x39)
        || (scalar.value >= 0x41 && scalar.value <= 0x5A)
        || (scalar.value >= 0x61 && scalar.value <= 0x7A)
}

private func isAllowedUniversalLinkComponents(_ comps: URLComponents) -> Bool {
    guard comps.user == nil, comps.password == nil else { return false }
    guard let scheme = comps.scheme?.lowercased(),
          let host = comps.host?.lowercased(),
          !host.isEmpty
    else {
        return false
    }
    if scheme == "https" {
        if let port = comps.port, port != 443 {
            return false
        }
        return allowedUniversalLinkHosts.contains(host)
    }
    #if DEBUG
    if scheme == "http", (host == "127.0.0.1" || host == "localhost") {
        return true
    }
    #endif
    return false
}

private func pathSegmentsIfSafe(_ comps: URLComponents) -> [String]? {
    let encodedPath = comps.percentEncodedPath.lowercased()
    if encodedPath.contains("%2f") || encodedPath.contains("%5c") {
        return nil
    }
    let segments = comps.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
    if segments.contains(where: { $0 == "." || $0 == ".." }) {
        return nil
    }
    return segments
}

private func extractLinkSegment(
    _ raw: String,
    appHosts: Set<String>,
    webPrefixes: Set<String>
) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty,
          !trimmed.contains("\\"),
          trimmed.contains("://"),
          let comps = URLComponents(string: trimmed),
          comps.user == nil,
          comps.password == nil,
          let scheme = comps.scheme?.lowercased(),
          let segments = pathSegmentsIfSafe(comps)
    else {
        return nil
    }

    if allowedCustomAppSchemes.contains(scheme) {
        guard let host = comps.host?.lowercased(),
              appHosts.contains(host),
              segments.count == 1
        else {
            return nil
        }
        return segments[0]
    }

    if isAllowedUniversalLinkComponents(comps),
       segments.count == 2,
       webPrefixes.contains(segments[0].lowercased())
    {
        return segments[1]
    }

    return nil
}

/// Extracts an 8-char alphanumeric invite code from a raw code, relative `/join/` or `/c/` path,
/// custom app link (`clubpoker://join/ABCD1234`, `acekicker://join/ABCD1234`), or allowlisted HTTPS
/// Universal Link (`https://acekicker.app/join/ABCD1234`, `https://api.acekicker.app/join/ABCD1234`).
public func extractClubInviteCode(_ raw: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, !trimmed.contains("\\") else { return nil }

    let candidate: String
    if trimmed.contains("://") {
        guard let seg = extractLinkSegment(trimmed, appHosts: ["join", "c"], webPrefixes: ["join", "c"]) else {
            return nil
        }
        candidate = seg
    } else if trimmed.hasPrefix("/") {
        var pathOnly = trimmed
        if let qIdx = pathOnly.firstIndex(of: "?") {
            pathOnly = String(pathOnly[..<qIdx])
        }
        if let hIdx = pathOnly.firstIndex(of: "#") {
            pathOnly = String(pathOnly[..<hIdx])
        }
        let lowerPath = pathOnly.lowercased()
        if lowerPath.contains("%2f") || lowerPath.contains("%5c") {
            return nil
        }
        let segments = pathOnly.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard segments.count == 2,
              ["join", "c"].contains(segments[0].lowercased())
        else {
            return nil
        }
        candidate = segments[1]
    } else {
        guard !trimmed.contains("/"),
              !trimmed.contains(":"),
              !trimmed.contains("?"),
              !trimmed.contains("#")
        else {
            return nil
        }
        candidate = trimmed
    }

    guard candidate.count == 8,
          candidate.unicodeScalars.allSatisfy(isAsciiAlphanumeric)
    else {
        return nil
    }
    return candidate.uppercased()
}

/// Extracts a scheduled game invite code from `clubpoker://game/<CODE>`, `acekicker://game/<CODE>`,
/// or an allowlisted HTTPS Universal Link (`https://acekicker.app/game/<CODE>`).
public func extractGameScheduleInviteCode(_ raw: String) -> String? {
    guard let code = extractLinkSegment(raw, appHosts: ["game"], webPrefixes: ["game"]) else {
        return nil
    }
    guard code.count >= 6, code.count <= 12,
          code.unicodeScalars.allSatisfy(isAsciiAlphanumeric)
    else {
        return nil
    }
    return code.uppercased()
}

/// Extracts a tournament invite code from `clubpoker://tourney/<CODE>`, `acekicker://tourney/<CODE>`,
/// or an allowlisted HTTPS Universal Link (`https://acekicker.app/tourney/<CODE>`).
public func extractTournamentInviteCode(_ raw: String) -> String? {
    guard let code = extractLinkSegment(raw, appHosts: ["tourney"], webPrefixes: ["tourney"]) else {
        return nil
    }
    guard code.count >= 4, code.count <= 32,
          code.unicodeScalars.allSatisfy({ isAsciiAlphanumeric($0) || $0 == "_" || $0 == "-" })
    else {
        return nil
    }
    return code.uppercased()
}

/// Extracts a table room code or numeric table ID from a shared table link
/// (`clubpoker://t/<CODE>`, `acekicker://t/<CODE>`, `clubpoker://table/<CODE>`,
/// or an allowlisted HTTPS Universal Link `https://acekicker.app/t/<CODE>`).
public func extractTableRoomCode(_ raw: String) -> String? {
    guard let code = extractLinkSegment(raw, appHosts: ["t", "table"], webPrefixes: ["t"]) else {
        return nil
    }
    guard !code.isEmpty,
          code.count <= LobbyInputValidator.maxCodeOrIdLength,
          code.unicodeScalars.allSatisfy(isAsciiAlphanumeric)
    else {
        return nil
    }
    return code.uppercased()
}

/// Extracts a shared hand replay slug from `clubpoker://h/<slug>`, `acekicker://h/<slug>`,
/// or an allowlisted HTTPS Universal Link (`https://acekicker.app/h/<slug>`).
public func extractSharedHandSlug(_ raw: String) -> String? {
    guard let slug = extractLinkSegment(raw, appHosts: ["h"], webPrefixes: ["h"]) else {
        return nil
    }
    guard !slug.isEmpty,
          slug.count <= 64,
          slug.unicodeScalars.allSatisfy({ isAsciiAlphanumeric($0) || $0 == "-" || $0 == "_" })
    else {
        return nil
    }
    return slug
}
