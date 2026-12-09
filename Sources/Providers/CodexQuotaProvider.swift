import Foundation

/// Reads ChatGPT / Codex subscription limits via a compatible local CLI (default: `magpie`).
///
/// Expected commands:
/// - `<cli> accounts codex --json`
/// - `<cli> provider account-weight codex`
enum CodexQuotaProvider {
    enum Failure: LocalizedError {
        case executableMissing
        case commandFailed(String)
        case invalidWeights

        var errorDescription: String? {
            switch self {
            case .executableMissing:
                "找不到 Codex/Magpie CLI，请在 ~/.config/quota-bar/config.json 中配置路径。"
            case .commandFailed(let command):
                "无法读取\(command)，请稍后重试。"
            case .invalidWeights:
                "无法识别账号权重输出。"
            }
        }
    }

    private struct Window: Decodable {
        let name: String
        let used: Double?
        let remaining: Double?
        let resetsAt: String?

        var remainingPercent: Double? {
            guard let percent = remaining ?? used.map({ 100 - $0 }), percent.isFinite else { return nil }
            return min(100, max(0, percent))
        }
    }

    private struct Account: Decodable {
        let user: String
        let plan: String?
        let on: Bool
        let windows: [Window]?

        var key: String { user.trimmingCharacters(in: .whitespaces).lowercased() }

        var planName: String {
            guard let plan = plan?.trimmingCharacters(in: .whitespacesAndNewlines), !plan.isEmpty else {
                return "套餐未知"
            }
            switch plan.lowercased() {
            case "prolite", "pro_lite": return "Pro 5x"
            default: return plan.replacingOccurrences(of: "_", with: " ").capitalized
            }
        }

        func limit(named name: String) -> QuotaLimit? {
            guard let window = windows?.first(where: { $0.name == name }),
                  let remaining = window.remainingPercent else { return nil }
            return QuotaLimit(remaining: remaining, resetTime: window.resetsAt.flatMap(QuotaLimit.parseResetTime))
        }
    }

    static func read(config: QuotaBarConfig) throws -> QuotaReading {
        let providerConfig = config.providerConfig(for: .codex)
        guard let executable = executableURL(config: providerConfig) else {
            throw Failure.executableMissing
        }
        var extraEnv = providerConfig.env ?? [:]
        extraEnv["DO_NOT_TRACK"] = extraEnv["DO_NOT_TRACK"] ?? "1"

        let data = try run(executable, ["accounts", "codex", "--json"], env: extraEnv, label: "账号额度")
        let accounts = try JSONDecoder().decode([Account]?.self, from: data) ?? []
        let enabled = accounts.filter(\.on)

        var weights: [String: Double] = [:]
        if !enabled.isEmpty {
            let output = try run(executable, ["provider", "account-weight", "codex"], env: extraEnv, label: "账号权重")
            weights = try parseWeights(String(decoding: output, as: UTF8.self))
        }

        func weightedRemaining(_ name: String) -> QuotaLimit? {
            var totalWeight = 0.0
            var totalRemaining = 0.0
            for account in enabled {
                guard let remaining = account.windows?.first(where: { $0.name == name })?.remainingPercent else {
                    continue
                }
                let weight = weights[account.key, default: 1]
                totalWeight += weight
                totalRemaining += remaining * weight
            }
            guard totalWeight > 0 else { return nil }
            return QuotaLimit(remaining: totalRemaining / totalWeight)
        }

        let quota = QuotaSnapshot(weekly: weightedRemaining("7 days"), fiveHours: weightedRemaining("5 hours"))
        let accountQuotas = enabled.map { account in
            let snapshot = QuotaSnapshot(weekly: account.limit(named: "7 days"), fiveHours: account.limit(named: "5 hours"))
            let rawEmail = account.user.trimmingCharacters(in: .whitespacesAndNewlines)
            let label = rawEmail.isEmpty
                ? "邮箱未知"
                : QuotaBarConfig.maskIfNeeded(rawEmail, enabled: config.maskAccountEmails)
            return AccountQuota(label: label, planName: account.planName, quota: snapshot)
        }
        return QuotaReading(
            enabledCount: enabled.count,
            groups: [.chatGPT: quota],
            readAt: Date(),
            accounts: accountQuotas
        )
    }

    static func parseWeights(_ output: String) throws -> [String: Double] {
        var weights: [String: Double] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            guard let separator = line.range(of: " · weight ", options: .backwards) else { continue }
            let account = line[..<separator.lowerBound].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[separator.upperBound...].trimmingCharacters(in: .whitespaces)
            guard !account.isEmpty, let weight = Int(value), weight > 0 else {
                throw Failure.invalidWeights
            }
            weights[account] = Double(weight)
        }
        guard !weights.isEmpty else { throw Failure.invalidWeights }
        return weights
    }

    static func executableURL(config: QuotaBarConfig.ProviderConfig) -> URL? {
        QuotaBarConfig.resolveExecutable(
            configured: config.executable,
            envKeys: ["QUOTA_BAR_CODEX_PATH", "MAGPIE_QUOTA_EXECUTABLE"],
            binaryName: "magpie",
            standardCandidates: [
                "/Applications/magpie.app/Contents/MacOS/magpie",
                "~/Applications/magpie.app/Contents/MacOS/magpie",
                "/opt/homebrew/bin/magpie",
                "/usr/local/bin/magpie",
                "~/.local/bin/magpie",
            ]
        )
    }

    private static func run(_ executable: URL, _ arguments: [String], env: [String: String], label: String) throws -> Data {
        guard let result = try? QuotaCommand.run(executable, arguments, environment: env),
              result.status == 0 else {
            throw Failure.commandFailed(label)
        }
        return result.output
    }
}
