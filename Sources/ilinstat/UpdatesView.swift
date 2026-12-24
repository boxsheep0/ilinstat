#if !APP_STORE
import AppKit

extension AppLanguage {
    var updates: String { text("Updates", "更新", "更新") }

    func updateDescription(_ status: UpdateStatus) -> String {
        switch status {
        case .idle: updates
        case .noUpdate: text("No updates available", "暫無可用更新", "暂无可用更新")
        case .previouslyNoUpdate: text("No updates at last check", "上次檢查未發現更新", "上次检查未发现更新")
        case .previouslyAvailable(let v): text("Last check found \(v)", "上次檢查發現 \(v)", "上次检查发现 \(v)")
        case .connectionFailed: text("Can’t reach the update server", "無法連接更新伺服器", "无法连接更新服务器")
        case .failed: text("Update failed", "更新失敗", "更新失败")
        case .unavailable: text("Updates unavailable in this build", "此版本無法檢查更新", "此版本无法检查更新")
        case .available(let v): text("Version \(v) available", "可更新至 \(v)", "可更新至 \(v)")
        case .downloading(let v): text("Downloading \(v)…", "正在下載 \(v)…", "正在下载 \(v)…")
        case .onQuit(let v): text("\(v) will install on quit", "下次結束時安裝 \(v)", "下次退出时安装 \(v)")
        }
    }

    func lastCheck(_ date: Date?) -> String {
        guard let date else { return text("No successful check yet", "尚未成功檢查", "尚未成功检查") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: text("en", "zh-Hant", "zh-Hans"))
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return text("Last successful check", "上次成功檢查", "上次成功检查") + "  " + formatter.string(from: date)
    }
}

final class UpdatesView: NSView {
    override var isFlipped: Bool { true }
    private let center: UpdateCenter
    private let status = NSTextField(labelWithString: "")
    private let lastCheck = NSTextField(labelWithString: "")
    private let dailyLabel = NSTextField(labelWithString: "")
    private let installLabel = NSTextField(labelWithString: "")
    private let daily = NSSwitch()
    private let install = NSSwitch()
    private let check = NSButton(title: "", target: nil, action: nil)
    private let done = NSButton(title: "", target: nil, action: nil)

    init(center: UpdateCenter, language: AppLanguage) {
        self.center = center
        super.init(frame: NSRect(x: 0, y: 0, width: PanelStyle.width, height: 248))
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let title = NSTextField(labelWithString: "ilinstat " + (version ?? ""))
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.frame = NSRect(x: 22, y: 19, width: 242, height: 24)
        addSubview(title)

        done.usePanelStyle()
        done.frame = NSRect(x: bounds.width - 99, y: 13, width: 84, height: 36)
        done.target = self
        done.action = #selector(dismiss)
        addSubview(done)

        status.font = .systemFont(ofSize: 14, weight: .medium)
        status.frame = NSRect(x: 22, y: 56, width: bounds.width - 44, height: 21)
        status.lineBreakMode = .byTruncatingTail
        lastCheck.font = .systemFont(ofSize: 12)
        lastCheck.textColor = .secondaryLabelColor
        lastCheck.frame = NSRect(x: 22, y: 78, width: bounds.width - 44, height: 19)
        addSubview(status)
        addSubview(lastCheck)

        let inset = PanelStyle.inset
        addSubview(PanelStyle.group(in: NSRect(x: inset, y: 108, width: bounds.width - 2 * inset, height: 82)))
        for (label, control, y) in [(dailyLabel, daily, CGFloat(131)), (installLabel, install, CGFloat(167))] {
            control.sizeToFit()
            let x = bounds.width - 26 - control.frame.width
            control.setFrameOrigin(NSPoint(x: x, y: y - control.frame.height / 2))
            label.frame = NSRect(x: 26, y: y - 9, width: x - 30, height: 19)
            control.target = self
            control.action = #selector(toggle(_:))
            addSubview(label)
            addSubview(control)
        }
        check.usePanelStyle()
        check.frame = NSRect(x: inset, y: 200, width: bounds.width - 2 * inset, height: 36)
        check.keyEquivalent = "\r"
        check.target = self
        check.action = #selector(checkNow)
        addSubview(check)
        refresh(language)
    }

    required init?(coder: NSCoder) { nil }

    func refresh(_ language: AppLanguage) {
        done.title = language.done
        dailyLabel.stringValue = language.text("Check daily", "每天檢查更新", "每天检查更新")
        installLabel.stringValue = language.text("Auto-download and install on quit", "自動下載並在結束時安裝", "自动下载并在退出时安装")
        daily.setAccessibilityLabel(dailyLabel.stringValue)
        install.setAccessibilityLabel(installLabel.stringValue)
        daily.isEnabled = center.enabled
        daily.state = center.automatic ? .on : .off
        install.isEnabled = center.allowsInstallation
        install.state = center.installs ? .on : .off
        installLabel.textColor = install.isEnabled ? .labelColor : .disabledControlTextColor
        let result = center.record.status
        lastCheck.stringValue = language.lastCheck(center.record.lastSuccess)
        status.stringValue = language.updateDescription(result)
        let checkNow = language.text("Check for Updates…", "立即檢查更新…", "立即检查更新…")
        if case .downloading = result {
            check.title = language.text("Show Progress", "顯示進度", "显示进度")
        } else if center.checking {
            status.stringValue = language.text("Checking for updates…", "正在檢查更新…", "正在检查更新…")
            check.title = checkNow
        } else if case .previouslyAvailable = result {
            check.title = checkNow
        } else if result.offeredVersion != nil {
            check.title = language.text("View Update…", "查看更新…", "查看更新…")
        } else if result == .failed || result == .connectionFailed {
            check.title = language.text("Retry", "重試", "重试")
        } else {
            check.title = checkNow
        }
        check.isEnabled = center.canCheck
    }

    @objc private func toggle(_ sender: NSSwitch) {
        if sender === daily { center.setAutomatic(daily.state == .on) }
        else { center.setInstalls(install.state == .on) }
    }

    @objc private func dismiss() { window?.close() }

    @objc private func checkNow() {
        guard center.canCheck else { return }
        dismiss()
        center.check()
    }
}
#endif
