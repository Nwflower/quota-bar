import AppKit
import ServiceManagement

@MainActor
final class QuotaMenuBar: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private typealias MenuRow = (title: String, isHeading: Bool)

    private var config = QuotaBarConfig.load()
    private lazy var statusItem: NSStatusItem = {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "QuotaBar"
        return item
    }()
    private let refreshItem = NSMenuItem(title: "立即刷新", action: #selector(refreshAll), keyEquivalent: "r")
    private let loginItem = NSMenuItem(title: "登录时自动启动", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
    private let logos = Dictionary(uniqueKeysWithValues: [
        (.chatGPT as QuotaGroup, "Blossom"),
        (.claude, "Claude"),
        (.gemini, "Gemini"),
        (.claudeAndGPT, "Claude"),
    ].compactMap { group, resource -> (QuotaGroup, NSImage)? in
        guard let url = Bundle.main.url(forResource: resource, withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        return (group, image)
    })

    private var chatGPTItems: [NSMenuItem] = []
    private var claudeItems: [NSMenuItem] = []
    private var antigravityItems: [NSMenuItem] = []
    private let providerSeparator = NSMenuItem.separator()
    private let claudeStatus = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let claudeSeparator = NSMenuItem.separator()
    private let antigravityStatus = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private var readings: [QuotaSource: QuotaReading] = [:]
    private var refreshErrors: [QuotaSource: String] = [:]
    private var refreshTimers: [QuotaSource: Timer] = [:]
    private var pendingReads: Set<QuotaSource> = []
    private var antigravityBackoff: TimeInterval?

    private var enabledSources: [QuotaSource] {
        QuotaSource.allCases.filter { $0.isEnabled(using: config) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        menu.addItem(providerSeparator)
        menu.addItem(claudeStatus)
        menu.addItem(claudeSeparator)
        menu.addItem(antigravityStatus)
        menu.addItem(.separator())

        refreshItem.target = self
        menu.addItem(refreshItem)
        loginItem.target = self
        menu.addItem(loginItem)

        let quit = NSMenuItem(title: "退出 Quota Bar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)

        statusItem.menu = menu
        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.imageScaling = .scaleNone
        statusItem.button?.setAccessibilityIdentifier("QuotaBar")
        statusItem.button?.setAccessibilityLabel("QuotaBar")

        display()
        refreshAll()
    }

    func menuWillOpen(_ menu: NSMenu) {
        config = QuotaBarConfig.load()
        let status = SMAppService.mainApp.status
        loginItem.state = status == .enabled ? .on : .off
        loginItem.title = status == .requiresApproval ? "在系统设置中允许登录时启动…" : "登录时自动启动"
        display()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled:
                try service.unregister()
            case .requiresApproval:
                SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "无法修改登录项"
            alert.runModal()
        }
    }

    @objc private func refreshAll() {
        config = QuotaBarConfig.load()
        for source in enabledSources {
            // Manual refresh also respects an active rate-limit delay.
            if source == .antigravity, antigravityBackoff != nil { continue }
            refresh(source)
        }
    }

    @objc private func refreshFromTimer(_ timer: Timer) {
        guard let source = timer.userInfo as? QuotaSource else { return }
        config = QuotaBarConfig.load()
        guard source.isEnabled(using: config) else { return }
        refresh(source)
    }

    private func refresh(_ source: QuotaSource) {
        guard pendingReads.insert(source).inserted else { return }
        refreshTimers.removeValue(forKey: source)?.invalidate()
        updateRefreshItem()
        let activeConfig = config
        DispatchQueue.global(qos: .utility).async {
            let result = Result { try source.read(using: activeConfig) }
            DispatchQueue.main.async { [self] in
                finishRefresh(source, result: result)
            }
        }
    }

    private func finishRefresh(_ source: QuotaSource, result: Result<QuotaReading, Error>) {
        pendingReads.remove(source)
        let baseInterval = source.refreshInterval(using: config)
        let delay: TimeInterval
        switch result {
        case .success(let reading):
            readings[source] = reading
            refreshErrors[source] = nil
            if source == .antigravity { antigravityBackoff = nil }
            delay = baseInterval
        case .failure(let error):
            refreshErrors[source] = (error as? LocalizedError)?.errorDescription ?? "无法识别额度数据。"
            if source == .antigravity, (error as? AntigravityQuotaProvider.Failure) == .rateLimited {
                delay = min(3600, (antigravityBackoff ?? baseInterval) * 2)
                antigravityBackoff = delay
            } else {
                if source == .codex { readings[source] = nil }
                if source == .antigravity { antigravityBackoff = nil }
                delay = baseInterval
            }
        }
        let timer = Timer(
            timeInterval: delay,
            target: self,
            selector: #selector(refreshFromTimer(_:)),
            userInfo: source,
            repeats: false
        )
        timer.tolerance = 5
        refreshTimers[source] = timer
        RunLoop.main.add(timer, forMode: .common)
        updateRefreshItem()
        display()
    }

    private func updateRefreshItem() {
        refreshItem.isEnabled = enabledSources.contains { source in
            !pendingReads.contains(source) && !(source == .antigravity && antigravityBackoff != nil)
        }
    }

    private func display() {
        var meters: [(icon: NSImage, label: String)] = []
        var descriptions: [String] = []
        let now = Date()
        let hiddenGroups = config.hiddenStatusBarGroups

        if let menu = statusItem.menu {
            let codexOn = QuotaSource.codex.isEnabled(using: config)
            let claudeOn = QuotaSource.claude.isEnabled(using: config)
            let agyOn = QuotaSource.antigravity.isEnabled(using: config)

            Self.updateMenuRows(codexOn ? chatGPTMenuRows(now: now) : [], before: providerSeparator, in: menu, items: &chatGPTItems)
            providerSeparator.isHidden = !(codexOn && (claudeOn || agyOn))

            Self.updateMenuRows(claudeOn ? claudeMenuRows(now: now) : [], before: claudeStatus, in: menu, items: &claudeItems)
            claudeStatus.isHidden = !claudeOn
            if claudeOn { updateClaudeStatus() }
            claudeSeparator.isHidden = !(claudeOn && agyOn)

            Self.updateMenuRows(agyOn ? antigravityMenuRows(now: now) : [], before: antigravityStatus, in: menu, items: &antigravityItems)
            antigravityStatus.isHidden = !agyOn
            if agyOn { updateAntigravityStatus() }
        }

        for source in enabledSources {
            let reading = readings[source]
            for group in source.groups {
                let quota = reading?.groups[group]
                let readAt = reading?.readAt ?? now
                let weekly = quota?.weekly?.remaining(at: now, readAt: readAt).map(QuotaSnapshot.percent) ?? "—"
                let fiveHoursRemaining = quota?.fiveHours?.remaining(at: now, readAt: readAt)
                let fiveHours = fiveHoursRemaining.map(QuotaSnapshot.percent) ?? "—"
                let limits = "7 天余量 \(weekly) · 5 小时余量 \(fiveHours)"
                descriptions.append("\(group.rawValue) · \(limits)")
                if hiddenGroups.contains(group) { continue }
                let icon = StatusIconRenderer.statusIcon(logo: logos[group], fiveHoursRemaining: fiveHoursRemaining)
                meters.append((icon, weekly))
            }
        }

        guard let button = statusItem.button else { return }
        button.image = StatusIconRenderer.statusImage(meters)
        button.toolTip = descriptions.joined(separator: "\n")
    }

    private func chatGPTMenuRows(now: Date) -> [MenuRow] {
        if let reading = readings[.codex], !reading.accounts.isEmpty {
            return reading.accounts.flatMap { account in
                [("ChatGPT · \(account.planName) · \(account.label)", true)]
                    + Self.quotaRows(account.quota, now: now, readAt: reading.readAt)
            }
        }
        let status = refreshErrors[.codex] ?? (readings[.codex] == nil ? "正在读取 Codex 额度…" : "没有已启用的账号")
        return [("ChatGPT", true), (status, false)]
    }

    private func claudeMenuRows(now: Date) -> [MenuRow] {
        guard let reading = readings[.claude], !reading.accounts.isEmpty else {
            return [("Claude", true)]
        }
        return reading.accounts.flatMap { account in
            [("Claude · \(account.planName) · \(account.label)", true)]
                + Self.quotaRows(account.quota, now: now, readAt: reading.readAt)
        }
    }

    private func updateClaudeStatus() {
        let reading = readings[.claude]
        if let error = refreshErrors[.claude] {
            var message = error
            if let reading {
                message += " 上次成功 \(reading.readAt.formatted(date: .abbreviated, time: .shortened))"
            }
            claudeStatus.title = message
        } else if let reading {
            claudeStatus.title = "Cage · 额度记录于 \(reading.readAt.formatted(date: .abbreviated, time: .shortened))"
        } else {
            claudeStatus.title = "正在从 Cage 读取 Claude 额度…"
        }
    }

    private func antigravityMenuRows(now: Date) -> [MenuRow] {
        guard let reading = readings[.antigravity] else {
            return [("Antigravity", true)]
        }
        return QuotaSource.antigravity.groups.flatMap { group in
            [("Antigravity · \(group.rawValue)", true)]
                + Self.quotaRows(reading.groups[group], now: now, readAt: reading.readAt)
        }
    }

    private static func quotaRows(_ quota: QuotaSnapshot?, now: Date, readAt: Date) -> [MenuRow] {
        var rows: [MenuRow] = []
        if let fiveHours = quota?.fiveHours {
            rows.append((limitTitle("五小时额度", limit: fiveHours, now: now, readAt: readAt), false))
        }
        rows.append((limitTitle("七日额度", limit: quota?.weekly, now: now, readAt: readAt), false))
        return rows
    }

    private static func updateMenuRows(
        _ rows: [MenuRow],
        before anchor: NSMenuItem,
        in menu: NSMenu,
        items: inout [NSMenuItem]
    ) {
        while items.count > rows.count {
            menu.removeItem(items.removeLast())
        }
        for (index, row) in rows.enumerated() {
            if index == items.count {
                let item = NSMenuItem(title: "", action: nil, keyEquivalent: "")
                items.append(item)
                menu.insertItem(item, at: menu.index(of: anchor))
            }
            let item = items[index]
            item.title = row.title
            item.attributedTitle = row.isHeading ? menuHeading(row.title) : nil
        }
    }

    private func updateAntigravityStatus() {
        let reading = readings[.antigravity]
        if let error = refreshErrors[.antigravity] {
            var message = error
            if let reading {
                message += " 上次成功 \(reading.readAt.formatted(date: .abbreviated, time: .shortened))"
            }
            if antigravityBackoff != nil, let retry = refreshTimers[.antigravity]?.fireDate {
                message += " · \(retry.formatted(date: .omitted, time: .shortened)) 重试"
            }
            antigravityStatus.title = message
        } else if let reading {
            antigravityStatus.title = "Antigravity CLI · 更新于 \(reading.readAt.formatted(date: .abbreviated, time: .shortened))"
        } else {
            antigravityStatus.title = "正在读取 Antigravity CLI…"
        }
    }

    private static func menuHeading(_ title: String) -> NSAttributedString {
        NSAttributedString(string: title, attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
    }

    private static func limitTitle(_ label: String, limit: QuotaLimit?, now: Date, readAt: Date) -> String {
        let percent = limit?.remaining(at: now, readAt: readAt).map(QuotaSnapshot.percent) ?? "—"
        let title = "\(label) \(percent)"
        guard let reset = limit?.resetTime else { return title }
        let seconds = reset.timeIntervalSince(now)
        guard seconds > 0 else { return "\(title) · 等待重置" }
        let minutes = Int(seconds / 60)
        let hours = minutes / 60
        let countdown: String
        if hours >= 24 {
            countdown = "\(hours / 24)d" + (hours % 24 == 0 ? "" : "\(hours % 24)h")
        } else if hours > 0 {
            countdown = "\(hours)h" + (minutes % 60 == 0 ? "" : "\(minutes % 60)min")
        } else {
            countdown = minutes == 0 ? "<1min" : "\(minutes)min"
        }
        return "\(title) · \(countdown)后重置"
    }
}

let command = CommandLine.arguments.dropFirst().first
if command == "--enable-login" || command == "--login-status" {
    let service = SMAppService.mainApp
    do {
        if command == "--enable-login", service.status != .enabled, service.status != .requiresApproval {
            try service.register()
        }
        switch service.status {
        case .enabled:
            print("enabled")
        case .requiresApproval:
            print("requires approval")
            exit(EXIT_FAILURE)
        default:
            print("not registered")
            exit(EXIT_FAILURE)
        }
    } catch {
        FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
        exit(EXIT_FAILURE)
    }
} else if command == "--print-config" {
    let config = QuotaBarConfig.load()
    print("configPath=\(QuotaBarConfig.defaultConfigURL.path)")
    print("codex.enabled=\(QuotaSource.codex.isEnabled(using: config)) executable=\(CodexQuotaProvider.executableURL(config: config.providerConfig(for: .codex))?.path ?? "not found")")
    print("claude.enabled=\(QuotaSource.claude.isEnabled(using: config)) executable=\(ClaudeQuotaProvider.executableURL(config: config.providerConfig(for: .claude))?.path ?? "not found")")
    print("antigravity.enabled=\(QuotaSource.antigravity.isEnabled(using: config)) executable=\(AntigravityQuotaProvider.executableURL(config: config.providerConfig(for: .antigravity))?.path ?? "not found")")
} else if command == "--diagnose" {
    let config = QuotaBarConfig.load()
    do {
        let source: QuotaSource = switch CommandLine.arguments.dropFirst(2).first {
        case "antigravity": .antigravity
        case "claude": .claude
        default: .codex
        }
        let reading = try source.read(using: config)
        for group in source.groups {
            if source == .antigravity { print(group.rawValue) }
            let quota = reading.groups[group]
            print("weeklyRemaining=\(quota?.weekly.map { QuotaSnapshot.percent($0.remaining) } ?? "—")")
            print("fiveHourRemaining=\(quota?.fiveHours.map { QuotaSnapshot.percent($0.remaining) } ?? "—")")
            if source == .claude {
                print("weeklyResetsAt=\(quota?.weekly?.resetTime.map { $0.formatted(.iso8601) } ?? "—")")
                print("fiveHourResetsAt=\(quota?.fiveHours?.resetTime.map { $0.formatted(.iso8601) } ?? "—")")
            }
        }
        print("enabledAccounts=\(reading.enabledCount)")
    } catch {
        FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
        exit(EXIT_FAILURE)
    }
} else {
    let app = NSApplication.shared
    let controller = QuotaMenuBar()
    app.setActivationPolicy(.accessory)
    app.delegate = controller
    withExtendedLifetime(controller) { app.run() }
}
