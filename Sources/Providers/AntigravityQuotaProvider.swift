import Foundation

/// Reads Antigravity quota limits via the local `agy` CLI (`agy usage --json`).
enum AntigravityQuotaProvider {
    enum Failure: LocalizedError {
        case executableMissing
        case signInRequired
        case rateLimited
        case noQuota
        case commandFailed

        var errorDescription: String? {
            switch self {
            case .executableMissing:
                "找不到本地 Antigravity CLI (agy)，请在 ~/.config/quota-bar/config.json 中配置路径。"
            case .signInRequired:
                "请在 Antigravity CLI 中登录账号。"
            case .rateLimited:
                "Antigravity 暂时限流。"
            case .noQuota:
                "Antigravity 未返回可用的额度数据。"
            case .commandFailed:
                "无法从 Antigravity CLI 读取额度。"
            }
        }
    }

    private struct UsageReport: Decodable {
        let status: String
        let command: UsageCommand?
    }

    private struct UsageCommand: Decodable {
        let name: String
        let data: UsageData?
    }

    private struct UsageData: Decodable {
        let groups: [UsageGroup]?
    }

    private struct UsageGroup: Decodable {
        let buckets: [Bucket]?
    }

    private struct Bucket: Decodable {
        let id: String?
        let bucketId: String?
        let disabled: Bool?
        let remainingFraction: Double?
        let resetTime: String?

        var limit: QuotaLimit? {
            guard disabled != true, let fraction = remainingFraction, (0...1).contains(fraction) else {
                return nil
            }
            return QuotaLimit(remaining: fraction * 100, resetTime: resetTime.flatMap(QuotaLimit.parseResetTime))
        }
    }

    static func read(config: QuotaBarConfig) throws -> QuotaReading {
        let providerConfig = config.providerConfig(for: .antigravity)
        guard let executable = executableURL(config: providerConfig) else {
            throw Failure.executableMissing
        }
        var extraEnv = providerConfig.env ?? [:]
        extraEnv["AGY_CLI_DISABLE_AUTO_UPDATE"] = extraEnv["AGY_CLI_DISABLE_AUTO_UPDATE"] ?? "true"

        guard let result = try? QuotaCommand.run(
            executable,
            ["usage", "--json"],
            environment: extraEnv,
            directory: URL(fileURLWithPath: "/", isDirectory: true),
            timeout: 30
        ) else {
            throw Failure.commandFailed
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let report = try? decoder.decode(UsageReport.self, from: result.output)
        guard result.status == 0, report?.status == "SUCCESS", let command = report?.command, command.name == "usage" else {
            let diagnostic = String(decoding: result.errorOutput + result.output, as: UTF8.self)
            if diagnostic.range(
                of: #"\b429\b|resource[ _-]?exhausted|too many requests|rate[ _-]?limit"#,
                options: [.regularExpression, .caseInsensitive]
            ) != nil {
                throw Failure.rateLimited
            }
            if diagnostic.range(
                of: #"not signed in|not logged in|sign[ -]?in required|unauthenticated|login required"#,
                options: [.regularExpression, .caseInsensitive]
            ) != nil {
                throw Failure.signInRequired
            }
            throw Failure.commandFailed
        }

        let buckets = command.data?.groups?.flatMap { $0.buckets ?? [] } ?? []
        var limits: [String: QuotaLimit] = [:]
        for bucket in buckets {
            if let id = bucket.id ?? bucket.bucketId, let limit = bucket.limit, limits[id] == nil {
                limits[id] = limit
            }
        }
        let gemini = QuotaSnapshot(weekly: limits["gemini-weekly"], fiveHours: limits["gemini-5h"])
        let claude = QuotaSnapshot(weekly: limits["3p-weekly"], fiveHours: limits["3p-5h"])
        guard gemini.weekly != nil || gemini.fiveHours != nil || claude.weekly != nil || claude.fiveHours != nil else {
            throw Failure.noQuota
        }
        return QuotaReading(
            enabledCount: 1,
            groups: [.gemini: gemini, .claudeAndGPT: claude],
            readAt: Date()
        )
    }

    static func executableURL(config: QuotaBarConfig.ProviderConfig) -> URL? {
        QuotaBarConfig.resolveExecutable(
            configured: config.executable,
            envKeys: ["QUOTA_BAR_ANTIGRAVITY_PATH", "QUOTA_BAR_AGY_PATH"],
            binaryName: "agy",
            standardCandidates: [
                "~/.local/bin/agy",
                "~/.gemini/bin/agy",
                "/opt/homebrew/bin/agy",
                "/usr/local/bin/agy",
            ]
        )
    }
}
