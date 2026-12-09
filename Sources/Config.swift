import Foundation

/// User configuration loaded from `~/.config/quota-bar/config.json` (or `QUOTA_BAR_CONFIG`).
///
/// All fields are optional. When no config file exists, Quota Bar discovers standard
/// CLI tools from `PATH`, Homebrew, `/Applications`, and `~/.local/bin`.
struct QuotaBarConfig: Decodable, Sendable {
    struct ProviderConfig: Decodable, Sendable {
        let enabled: Bool?
        let executable: String?
        let refreshInterval: TimeInterval?
        let env: [String: String]?

        static let empty = ProviderConfig(enabled: nil, executable: nil, refreshInterval: nil, env: nil)
    }

    struct ProvidersSection: Decodable, Sendable {
        let codex: ProviderConfig?
        let claude: ProviderConfig?
        let antigravity: ProviderConfig?
    }

    struct PrivacySection: Decodable, Sendable {
        let maskAccountEmails: Bool?
    }

    struct StatusBarSection: Decodable, Sendable {
        let hiddenGroups: [String]?
    }

    let providers: ProvidersSection?
    let privacy: PrivacySection?
    let statusBar: StatusBarSection?

    static let `default` = QuotaBarConfig(providers: nil, privacy: nil, statusBar: nil)

    static var defaultConfigURL: URL {
        let env = ProcessInfo.processInfo.environment
        if let custom = env["QUOTA_BAR_CONFIG"], !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: expandTilde(custom))
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("quota-bar", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    static func load(from url: URL = defaultConfigURL) -> QuotaBarConfig {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(QuotaBarConfig.self, from: data) else {
            return .default
        }
        return decoded
    }

    func providerConfig(for source: QuotaSource) -> ProviderConfig {
        switch source {
        case .codex: providers?.codex ?? .empty
        case .claude: providers?.claude ?? .empty
        case .antigravity: providers?.antigravity ?? .empty
        }
    }

    var maskAccountEmails: Bool {
        privacy?.maskAccountEmails ?? false
    }

    var hiddenStatusBarGroups: Set<QuotaGroup> {
        if let raw = statusBar?.hiddenGroups {
            return Set(raw.compactMap(QuotaGroup.init(rawValue:)))
        }
        // Keep Antigravity's secondary Claude & GPT bucket in the dropdown & tooltip by default.
        return [.claudeAndGPT]
    }

    static func maskIfNeeded(_ value: String, enabled: Bool) -> String {
        guard enabled else { return value }
        guard let at = value.firstIndex(of: "@") else {
            return value.count <= 2 ? value : "\(value.prefix(1))***"
        }
        let local = value[..<at]
        let domain = value[at...]
        guard let first = local.first else { return String(domain) }
        return "\(first)***\(domain)"
    }

    static func expandTilde(_ path: String) -> String {
        if path == "~" {
            return FileManager.default.homeDirectoryForCurrentUser.path
        }
        if path.hasPrefix("~/") {
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            return home + String(path.dropFirst())
        }
        return path
    }

    static func resolveExecutable(
        configured: String?,
        envKeys: [String],
        binaryName: String,
        standardCandidates: [String]
    ) -> URL? {
        let env = ProcessInfo.processInfo.environment
        let fm = FileManager.default

        // 1. Explicit environment variable override (highest priority)
        for key in envKeys {
            if let value = env[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                let expanded = expandTilde(value)
                if expanded.hasPrefix("/"), fm.isExecutableFile(atPath: expanded) {
                    return URL(fileURLWithPath: expanded)
                }
            }
        }

        // 2. Explicit config.json path
        if let configured = configured?.trimmingCharacters(in: .whitespacesAndNewlines), !configured.isEmpty {
            let expanded = expandTilde(configured)
            if expanded.hasPrefix("/"), fm.isExecutableFile(atPath: expanded) {
                return URL(fileURLWithPath: expanded)
            }
        }

        // 3. PATH lookup + standard installation locations
        let shellPaths = (env["PATH"] ?? "")
            .split(separator: ":")
            .map { "\($0)/\(binaryName)" }

        let allCandidates = shellPaths + standardCandidates.map(expandTilde)
        return allCandidates
            .first { $0.hasPrefix("/") && fm.isExecutableFile(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }
}
