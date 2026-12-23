import Foundation

public enum ServerPreset: String, CaseIterable, Sendable, Equatable, Hashable {
    case fly
    case flySandbox
    case local
    case lan
    case custom

    public var label: String {
        switch self {
        case .fly: return "Prod"
        case .flySandbox: return "Staging"
        case .local: return "Local :8443"
        case .lan: return "LAN :8443"
        case .custom: return "Custom"
        }
    }

    public var url: String? {
        switch self {
        case .fly: return ServerEnvironment.flyUrl
        case .flySandbox: return ServerEnvironment.flySandboxUrl
        case .local: return ServerEnvironment.localUrl
        case .lan:
            #if DEBUG
            return ServerEnvironment.macLanUrl
            #else
            return nil
            #endif
        case .custom: return nil
        }
    }
}

public enum ServerUrlError: Error, LocalizedError, Equatable, Sendable {
    case empty
    case containsWhitespace
    case unsupportedScheme(String)
    case missingHost
    case invalidPort
    case containsCredentials
    case containsQueryOrFragment
    case invalidUrl

    public var errorDescription: String? {
        switch self {
        case .empty: return "Server URL cannot be empty"
        case .containsWhitespace: return "Server URL must not contain whitespace"
        case let .unsupportedScheme(scheme):
            return "Unsupported URL scheme '\(scheme)' (only http or https is allowed)"
        case .missingHost: return "Server URL host cannot be empty"
        case .invalidPort: return "Invalid server URL or port"
        case .containsCredentials: return "Server URL must not contain credentials"
        case .containsQueryOrFragment: return "Server URL must not contain query parameters or fragments"
        case .invalidUrl: return "Invalid server URL"
        }
    }
}

public enum ServerEnvironment {
    public static let flyUrl = "https://api.acekicker.app"
    public static let flySandboxUrl = "https://staging-api.acekicker.app"
    public static let publicWebUrl = "https://acekicker.app"
    public static let localUrl = "http://127.0.0.1:8443"
    #if DEBUG
    public static let macLanUrl = "http://192.168.1.158:8443"
    public static let defaultServerUrl = localUrl
    public static let allowsFullServerPicker = true
    public static let allowsSandboxProdSwitch = true
    #elseif CLUBPOKER_SANDBOX_BUILD
    public static let defaultServerUrl = flySandboxUrl
    public static let allowsFullServerPicker = false
    public static let allowsSandboxProdSwitch = true
    #else
    public static let defaultServerUrl = flyUrl
    public static let allowsFullServerPicker = false
    public static let allowsSandboxProdSwitch = false
    #endif

    /// Validates and resolves a persisted or requested server URL for the active build flavor.
    public static func resolveAllowedServerUrl(
        _ rawUrl: String?,
        allowsFullPicker: Bool = allowsFullServerPicker,
        allowsSandboxProdSwitch: Bool = allowsSandboxProdSwitch,
        defaultUrl: String = defaultServerUrl
    ) -> String {
        var clean = (rawUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasSuffix("/") { clean.removeLast() }
        let lower = clean.lowercased()
        if lower == "https://club-poker-backend.fly.dev" || lower == "http://club-poker-backend.fly.dev" {
            clean = flyUrl
        } else if lower == "https://club-poker-sandbox.fly.dev" || lower == "http://club-poker-sandbox.fly.dev" {
            clean = flySandboxUrl
        }
        if allowsFullPicker {
            return clean.isEmpty ? defaultUrl : clean
        }
        if allowsSandboxProdSwitch {
            let norm = normalizeKey(clean)
            if norm == normalizeKey(flyUrl) {
                return flyUrl
            }
            return flySandboxUrl
        }
        return flyUrl
    }

    public static func normalizeKey(_ rawUrl: String) -> String {
        var s = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s.lowercased()
    }

    public static func isPrivateOrLanHost(_ host: String) -> Bool {
        var h = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if h.hasPrefix("[") && h.hasSuffix("]") {
            h = String(h.dropFirst().dropLast())
        }
        if h == "127.0.0.1"
            || h == "localhost"
            || h == "0.0.0.0"
            || h == "10.0.2.2"
            || h == "::1"
            || h.hasSuffix(".local")
        {
            return true
        }
        let parts = h.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 4,
           let a = Int(parts[0]),
           let b = Int(parts[1]),
           let c = Int(parts[2]),
           let d = Int(parts[3]),
           (0...255).contains(a),
           (0...255).contains(b),
           (0...255).contains(c),
           (0...255).contains(d)
        {
            return a == 10 || (a == 192 && b == 168) || (a == 172 && (16...31).contains(b))
        }
        return false
    }

    public static func isPrivateLanHost(_ host: String) -> Bool {
        isPrivateOrLanHost(host)
    }

    public static func presetFor(_ rawUrl: String) -> ServerPreset {
        switch normalizeKey(rawUrl) {
        case flyUrl:
            return .fly
        case flySandboxUrl:
            return .flySandbox
        case localUrl, "http://localhost:8443", "http://0.0.0.0:8443", "http://10.0.2.2:8443":
            return .local
        #if DEBUG
        case macLanUrl:
            return .lan
        #endif
        default:
            return .custom
        }
    }

    public static func shortLabel(_ rawUrl: String) -> String {
        var norm = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        while norm.hasSuffix("/") { norm.removeLast() }
        switch presetFor(norm) {
        case .fly:
            return "Prod"
        case .flySandbox:
            return "Staging"
        case .local:
            let lower = norm.lowercased()
            if lower.contains("localhost") { return "Localhost :8443" }
            if lower.contains("10.0.2.2") { return "Emulator :8443" }
            return "Local :8443"
        case .lan:
            return "LAN :8443"
        case .custom:
            if let comps = URLComponents(string: norm), let host = comps.host, !host.isEmpty {
                if let port = comps.port, port > 0 {
                    return "\(host):\(port)"
                }
                return host
            }
            var stripped = norm
            if stripped.lowercased().hasPrefix("https://") {
                stripped = String(stripped.dropFirst(8))
            } else if stripped.lowercased().hasPrefix("http://") {
                stripped = String(stripped.dropFirst(7))
            }
            return stripped.isEmpty ? "Custom" : stripped
        }
    }

    public static func normalizeAndValidateServerUrl(_ raw: String) -> Result<String, ServerUrlError> {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard !trimmed.isEmpty else { return .failure(.empty) }
        guard !trimmed.contains(where: { $0.isWhitespace }) else { return .failure(.containsWhitespace) }

        let candidate: String
        if let range = trimmed.range(of: "://") {
            let scheme = String(trimmed[..<range.lowerBound]).lowercased()
            guard scheme == "http" || scheme == "https" else {
                return .failure(.unsupportedScheme(scheme))
            }
            let rest = String(trimmed[range.upperBound...])
            guard !rest.isEmpty else { return .failure(.missingHost) }
            candidate = "\(scheme)://\(rest)"
        } else {
            let authority = trimmed.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? trimmed
            if authority.contains("@") {
                return .failure(.containsCredentials)
            }
            if let colonIdx = authority.lastIndex(of: ":"), !authority.hasPrefix("[") || authority.contains("]:") {
                let portStr = String(authority[authority.index(after: colonIdx)...])
                guard let port = Int(portStr), (1...65535).contains(port) else {
                    return .failure(.invalidPort)
                }
            }
            candidate = "http://\(trimmed)"
        }

        if candidate.contains("?") || candidate.contains("#") {
            return .failure(.containsQueryOrFragment)
        }

        guard var comps = URLComponents(string: candidate) else {
            return .failure(.invalidUrl)
        }

        if comps.user != nil || comps.password != nil {
            return .failure(.containsCredentials)
        }
        if comps.query != nil || comps.fragment != nil {
            return .failure(.containsQueryOrFragment)
        }

        guard let host = comps.host?.trimmingCharacters(in: .whitespacesAndNewlines), !host.isEmpty else {
            return .failure(.missingHost)
        }

        // Validate explicit port range in candidate authority
        if let port = comps.port {
            guard (1...65535).contains(port) else { return .failure(.invalidPort) }
        } else {
            // URLComponents can ignore invalid ports like `:0` or `:99999` or non-numeric `:abc`
            let withoutScheme = candidate.components(separatedBy: "://").dropFirst().joined(separator: "://")
            let authority = withoutScheme.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? withoutScheme
            if let colonIdx = authority.lastIndex(of: ":"), !authority.hasSuffix("]") {
                let portStr = String(authority[authority.index(after: colonIdx)...])
                guard let port = Int(portStr), (1...65535).contains(port) else {
                    return .failure(.invalidPort)
                }
            }
        }

        comps.scheme = comps.scheme?.lowercased()
        comps.host = host.lowercased()

        let isLocal = isPrivateOrLanHost(host)
        if !isLocal && comps.scheme == "http" {
            comps.scheme = "https"
            if comps.port == 80 {
                comps.port = nil
            }
        }
        if comps.scheme == "https" && comps.port == 443 {
            comps.port = nil
        } else if comps.scheme == "http" && comps.port == 80 && isLocal {
            comps.port = nil
        }

        guard var result = comps.string else {
            return .failure(.invalidUrl)
        }
        while result.hasSuffix("/") { result.removeLast() }
        return .success(result)
    }
}
