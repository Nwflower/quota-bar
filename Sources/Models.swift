import Foundation

enum QuotaGroup: String, CaseIterable, Hashable, Sendable {
    case chatGPT = "ChatGPT"
    case claude = "Claude"
    case gemini = "Gemini"
    case claudeAndGPT = "Claude & GPT"
}

enum QuotaSource: String, CaseIterable, Hashable, Sendable {
    case codex
    case claude
    case antigravity

    var defaultRefreshInterval: TimeInterval {
        self == .antigravity ? 300 : 60
    }

    func refreshInterval(using config: QuotaBarConfig) -> TimeInterval {
        let configured = config.providerConfig(for: self).refreshInterval
        if let configured, configured >= 10 {
            return configured
        }
        return defaultRefreshInterval
    }

    func isEnabled(using config: QuotaBarConfig) -> Bool {
        config.providerConfig(for: self).enabled ?? true
    }

    func read(using config: QuotaBarConfig) throws -> QuotaReading {
        switch self {
        case .codex: try CodexQuotaProvider.read(config: config)
        case .claude: try ClaudeQuotaProvider.read(config: config)
        case .antigravity: try AntigravityQuotaProvider.read(config: config)
        }
    }

    var groups: [QuotaGroup] {
        switch self {
        case .codex: [.chatGPT]
        case .claude: [.claude]
        case .antigravity: [.gemini, .claudeAndGPT]
        }
    }
}

struct QuotaLimit: Sendable {
    let remaining: Double
    let resetTime: Date?

    init(remaining: Double, resetTime: Date? = nil) {
        self.remaining = remaining
        self.resetTime = resetTime
    }

    func remaining(at now: Date, readAt: Date) -> Double? {
        if let resetTime, readAt < resetTime, resetTime <= now { return nil }
        return remaining
    }

    static func parseResetTime(_ stamp: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(stamp))
            ?? (try? Date.ISO8601FormatStyle().parse(stamp))
    }
}

struct QuotaSnapshot: Sendable {
    let weekly: QuotaLimit?
    let fiveHours: QuotaLimit?

    static func percent(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }
}

struct AccountQuota: Sendable {
    let label: String
    let planName: String
    let quota: QuotaSnapshot
}

struct QuotaReading: Sendable {
    let enabledCount: Int
    let groups: [QuotaGroup: QuotaSnapshot]
    let readAt: Date
    let accounts: [AccountQuota]

    init(
        enabledCount: Int,
        groups: [QuotaGroup: QuotaSnapshot],
        readAt: Date,
        accounts: [AccountQuota] = []
    ) {
        self.enabledCount = enabledCount
        self.groups = groups
        self.readAt = readAt
        self.accounts = accounts
    }
}
