import Foundation

/// Reads Claude subscription limits from Claude Cage's read-only JSON agent interface
/// (`cage agent call claude-accounts.get`).
enum ClaudeQuotaProvider {
    enum Failure: LocalizedError {
        case cageMissing
        case commandFailed
        case accountLocked
        case cageError(String)
        case noQuota

        var errorDescription: String? {
            switch self {
            case .cageMissing:
                "找不到 Claude Cage，请在 ~/.config/quota-bar/config.json 中配置路径。"
            case .commandFailed:
                "无法从 Cage 读取 Claude 额度。"
            case .accountLocked:
                "Cage 账号已锁定，请先在 Cage 中解锁。"
            case .cageError(let message):
                "Cage：\(message)"
            case .noQuota:
                "Cage 还没有记录到 Claude 额度，在 Cage 里使用一次 Claude Code 后会出现。"
            }
        }
    }

    private struct Response: Decodable {
        let status: String
        let data: Roster?
        let error: ResponseError?
    }

    private struct ResponseError: Decodable {
        let code: String?
        let message: String?
    }

    private struct Roster: Decodable {
        let accounts: [Account]?
        let accountLocked: Bool?
    }

    private struct Account: Decodable {
        let name: String?
        let plan: String?
        let status: String?
        let quota: Quota?
    }

    private struct Quota: Decodable {
        let fiveHour: Window?
        let sevenDay: Window?
        let observedAt: TimeInterval?
    }

    private struct Window: Decodable {
        let usedPercentage: Double?
        let resetsAt: TimeInterval?

        var limit: QuotaLimit? {
            guard let used = usedPercentage, used.isFinite else { return nil }
            return QuotaLimit(
                remaining: min(100, max(0, 100 - used)),
                resetTime: resetsAt.map(Date.init(timeIntervalSince1970:))
            )
        }
    }

    static func read(config: QuotaBarConfig) throws -> QuotaReading {
        let providerConfig = config.providerConfig(for: .claude)
        guard let executable = executableURL(config: providerConfig) else {
            throw Failure.cageMissing
        }
        guard let result = try? QuotaCommand.run(
            executable,
            ["agent", "call", "claude-accounts.get"],
            environment: providerConfig.env ?? [:],
            timeout: 20
        ) else {
            throw Failure.commandFailed
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let response = try? decoder.decode(Response.self, from: result.output) else {
            throw Failure.commandFailed
        }
        guard response.status == "completed", let roster = response.data else {
            if let message = response.error?.message, !message.isEmpty {
                throw Failure.cageError(message)
            }
            throw Failure.commandFailed
        }
        if roster.accountLocked == true { throw Failure.accountLocked }

        let observed = (roster.accounts ?? []).filter {
            $0.quota?.sevenDay?.limit != nil || $0.quota?.fiveHour?.limit != nil
        }
        let accounts = observed.map { account in
            let rawName = account.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let label = rawName.isEmpty
                ? "未命名账号"
                : QuotaBarConfig.maskIfNeeded(rawName, enabled: config.maskAccountEmails)
            return AccountQuota(
                label: label,
                planName: planName(account.plan),
                quota: QuotaSnapshot(weekly: account.quota?.sevenDay?.limit, fiveHours: account.quota?.fiveHour?.limit)
            )
        }
        guard let first = accounts.first else { throw Failure.noQuota }

        let observedAt = observed.first?.quota?.observedAt.map(Date.init(timeIntervalSince1970:)) ?? Date()
        return QuotaReading(
            enabledCount: accounts.count,
            groups: [.claude: first.quota],
            readAt: observedAt,
            accounts: accounts
        )
    }

    static func executableURL(config: QuotaBarConfig.ProviderConfig) -> URL? {
        QuotaBarConfig.resolveExecutable(
            configured: config.executable,
            envKeys: ["QUOTA_BAR_CLAUDE_PATH", "QUOTA_BAR_CAGE_PATH"],
            binaryName: "cage",
            standardCandidates: [
                "/Applications/Cage.app/Contents/Resources/cage",
                "~/Applications/Cage.app/Contents/Resources/cage",
                "/opt/homebrew/bin/cage",
                "/usr/local/bin/cage",
                "~/.local/bin/cage",
            ]
        )
    }

    private static func planName(_ plan: String?) -> String {
        guard let plan = plan?.trimmingCharacters(in: .whitespacesAndNewlines), !plan.isEmpty else {
            return "套餐未知"
        }
        return plan.replacingOccurrences(of: "_", with: " ").capitalized
    }
}
