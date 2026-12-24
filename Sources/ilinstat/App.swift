import AppKit
import ServiceManagement

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let metrics = Metrics()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var preferences = Preferences(defaults: .standard)
    private var graphics: MenuBarGraphics?
    private var appearanceObserver: NSKeyValueObservation?
    private var motion = MeterMotion()
    private var finishReaction: Task<Void, Never>?
    private var fonts = ReadingFonts()
    private var thermalLabels = ThermalLabels()
    private lazy var language = preferences.language.resolved()
    private let login = NSMenuItem(title: "", action: #selector(toggleLogin), keyEquivalent: "")
    private let settings = NSMenuItem(title: "", action: #selector(showSettings), keyEquivalent: ",")
    private let quit = NSMenuItem(title: "", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    private let options = NSMenu()
#if !APP_STORE
    private let updates = UpdateCenter()
    private let updateItem = NSMenuItem(title: "", action: #selector(showUpdates), keyEquivalent: "")
#endif
#if APP_STORE
    private var history = StoreHistory()
    private let coffee = NSMenuItem(title: "", action: #selector(showCoffee), keyEquivalent: "")
    private let support = NSMenuItem(title: "", action: #selector(openStorePage(_:)), keyEquivalent: "")
    private let privacy = NSMenuItem(title: "", action: #selector(openStorePage(_:)), keyEquivalent: "")
    private var tips: CoffeePanel?
#endif
    private var panel: MenuBarPanel?
    private var dashboard: DashboardPanel? { panel as? DashboardPanel }
    private var timer: DispatchSourceTimer?
    private var schedule = SamplingSchedule()
    private var previousCPU: CPUUsage?
    private var previousRAM: MemoryUsage?
    private var thermal = ProcessInfo.processInfo.thermalState

    static func main() {
        let application = NSApplication.shared
        let delegate = App()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
#if APP_STORE
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
        tips = CoffeePanel()
        coffee.target = self
#endif
        options.delegate = self
        settings.target = self
        login.target = self
        options.addItem(settings)
#if !APP_STORE
        updateItem.target = self
        options.addItem(updateItem)
        updates.onChange = { [weak self] in self?.refreshUpdates() }
        updates.start()
#endif
        options.addItem(login)
#if APP_STORE
        options.addItem(coffee)
        options.addItem(.separator())
        for link in [support, privacy] {
            link.target = self
            options.addItem(link)
        }
#endif
        options.addItem(.separator())
        options.addItem(quit)
        item.button?.target = self
        item.button?.action = #selector(statusClicked)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        appearanceObserver = item.button?.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self, self.graphics?.accents == true else { return }
                self.drawMeters()
            }
        }
        localize()
        NotificationCenter.default.addObserver(self, selector: #selector(systemLocaleChanged),
            name: NSLocale.currentLocaleDidChangeNotification, object: nil)

        let events = NSWorkspace.shared.notificationCenter
        events.addObserver(self, selector: #selector(pause), name: NSWorkspace.screensDidSleepNotification, object: nil)
        events.addObserver(self, selector: #selector(resume), name: NSWorkspace.screensDidWakeNotification, object: nil)
        events.addObserver(self, selector: #selector(closePanel), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(closePanel),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(thermalChanged),
            name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        resume()

        // Only the explicit install option requests registration. A normal
        // launch must respect changes made in System Settings.
        if CommandLine.arguments.contains("--enable-login"),
           [.notRegistered, .notFound].contains(SMAppService.mainApp.status) {
            do { try SMAppService.mainApp.register() }
            catch { NSLog("Login registration failed: %@", error.localizedDescription) }
        }
        if CommandLine.arguments.contains("--verify") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                guard let button = self.item.button, let cell = button.cell else { return }
                let status = SMAppService.mainApp.status
                let displayed = self.graphics == nil ? !button.title.isEmpty : button.image != nil
                let bounds = button.bounds
                let image = cell.imageRect(forBounds: bounds)
                let title = cell.titleRect(forBounds: bounds)
                let left = button.image == nil ? title.minX : image.minX
                let right = bounds.maxX - (button.title.isEmpty ? image.maxX : title.maxX)
                let aligned = [left, right].allSatisfy { abs($0 - MenuBarFormat.sideInset) <= 0.5 }
                let fits = displayed && aligned && bounds.width >= cell.cellSize.width && bounds.height >= cell.cellSize.height
                let reading = button.accessibilityLabel() ?? button.title
                let report = "\(reading) | fits=\(fits) | login=\(status == .enabled) | width=\(bounds.width) | margins=\(left),\(right)\n"
                FileHandle.standardOutput.write(Data(report.utf8))
            }
        }
    }

    @objc private func pause() {
        closePanel()
        finishReaction?.cancel()
        finishReaction = nil
        timer?.cancel()
        timer = nil
        metrics.reset()
    }

    @objc private func resume() {
        guard timer == nil else { return }
        motion = MeterMotion()
        thermal = ProcessInfo.processInfo.thermalState
        previousCPU = nil
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.setEventHandler { [weak self] in self?.sample() }
        timer = source
        previousRAM = metrics.ram()
#if APP_STORE
        history.append(ram: previousRAM)
#endif
        render()
        startIntervals()
        source.activate()
    }

    @objc nonisolated private func thermalChanged() {
        DispatchQueue.main.async {
            guard self.timer != nil else { return }
            self.thermal = ProcessInfo.processInfo.thermalState
            self.render()
            self.dashboard?.update(thermal: self.thermal)
        }
    }

    // Obtain the second CPU reading promptly, even for a one-minute interval.
    private func startIntervals() {
        guard let timer else { return }
        _ = metrics.cpu()
#if APP_STORE
        schedule = SamplingSchedule(start: .now() + .milliseconds(650), intervals: preferences.intervals)
#else
        dashboard?.sampleProcesses()
        schedule = SamplingSchedule(start: .now() + .milliseconds(650), intervals: preferences.intervals,
                                    includeProcesses: dashboard != nil)
#endif
        timer.schedule(deadline: schedule.deadline)
    }

    private func sample() {
        guard let timer else { return }
        let due = schedule.due()
        defer { timer.schedule(deadline: schedule.deadline, leeway: .milliseconds(150)) }
#if !APP_STORE
        if due.processes { dashboard?.sampleProcesses() }
#endif
        guard due.cpu || due.ram else { return }
        let newCPU = due.cpu ? metrics.cpu() : nil
        let newRAM = due.ram ? metrics.ram() : nil
        let cpu = newCPU ?? previousCPU
        if due.cpu && cpu == nil { schedule.retryFirstCPU() }
        let ram = newRAM ?? previousRAM
        let changed = cpu?.percent != previousCPU?.percent || ram?.percent != previousRAM?.percent
        var reaction: MeterReaction = []
        if preferences.cpuStyle == .catEyes || preferences.ramStyle == .catEyes ||
            preferences.cpuStyle == .officeWorker || preferences.ramStyle == .officeWorker {
            reaction = motion.sample(preferences: preferences, oldCPU: previousCPU?.percent, cpu: cpu?.percent,
                                     oldRAM: previousRAM?.percent, ram: ram?.percent,
                                     reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
        previousCPU = cpu
        previousRAM = ram
        if changed {
            render(reaction)
        } else if !reaction.isEmpty {
            drawMeters(reaction)
        }
#if APP_STORE
        history.append(cpu: newCPU, ram: newRAM)
        dashboard?.update(history: history)
#else
        dashboard?.update(cpu: newCPU, ram: newRAM)
#endif
    }

    private var menuBar: MenuBarFormat {
        MenuBarFormat(language: language, compact: preferences.compactMenuBar, labels: thermalLabels)
    }

    private func drawMeters(_ reaction: MeterReaction = []) {
        finishReaction?.cancel()
        finishReaction = nil
        guard let button = item.button, let graphics else { return }
        let dark = graphics.accents && button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        button.image = graphics.image(cpu: previousCPU?.percent, ram: previousRAM?.percent,
                                      thermal: thermal, reaction: reaction, dark: dark)
        if !reaction.isEmpty {
            finishReaction = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(145)) } catch { return }
                self?.finishReaction = nil
                self?.drawMeters()
            }
        }
    }

    private func render(_ reaction: MeterReaction = []) {
        guard let button = item.button else { return }
        let cpu = previousCPU?.percent
        let ram = previousRAM?.percent
        drawMeters(reaction)
        if fonts.usesSystem, graphics != nil {
            button.title = menuBar.title(cpu: cpu, ram: ram, thermal: thermal, graphics: graphics)
        } else {
            button.attributedTitle = menuBar.attributedTitle(cpu: cpu, ram: ram, thermal: thermal,
                                                             graphics: graphics, fonts: fonts)
        }
        let length = MenuBarFormat.width(image: button.image, title: button.attributedTitle,
                                         nativeGap: graphics?.nativeGap ?? 0)
        if item.length != length { item.length = length }
        let labeled = MenuBarFormat(language: language, compact: false)
        let reading = labeled.title(cpu: cpu, ram: ram, thermal: thermal)
        button.setAccessibilityLabel(reading)
        button.toolTip = reading
    }

    private func localize() {
        language = preferences.language.resolved()
        login.title = language.login
        settings.title = language.settings + "…"
#if !APP_STORE
        refreshUpdates()
#endif
        quit.title = language.quit
#if APP_STORE
        coffee.title = language.coffee + "…"
        support.title = language.text("Support", "聯絡支援", "联系支持")
        privacy.title = language.text("Privacy Policy", "隱私政策", "隐私政策")
#endif
        fonts = ReadingFonts(preferences.fonts)
        let font = fonts.menuLatin
        thermalLabels = preferences.personality.labels(in: language, custom: preferences.customThermal)
        graphics = MenuBarGraphics(preferences: preferences, font: font)
        if let button = item.button {
            button.font = font
            button.title = ""
            button.image = nil
            button.imagePosition = graphics == nil ? .noImage : (preferences.thermalIcon ? .imageOnly : .imageLeft)
            button.imageScaling = .scaleNone
        }
        render()
        if let button = item.button, let cell = button.cell, let layout = graphics, !layout.thermalIcon {
            let bounds = button.bounds
            let gap = cell.titleRect(forBounds: bounds).minX - cell.imageRect(forBounds: bounds).maxX
            if (0...MenuBarFormat.itemGap).contains(gap), gap != layout.nativeGap {
                graphics?.nativeGap = gap
                render()
            }
        }
    }

    @objc nonisolated private func systemLocaleChanged() {
        DispatchQueue.main.async { self.refreshSystemLanguage() }
    }

    private func refreshSystemLanguage() {
        guard preferences.language == .system, preferences.language.resolved() != language else { return }
        localize()
        if let settings = panel?.body as? SettingsView {
            settings.localize()
            panel?.title = language.settings
        } else if dashboard != nil {
            closePanel()
            showDashboard()
        }
    }

    @objc private func statusClicked(_ button: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            closePanel()
            options.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
        } else if panel != nil {
            closePanel()
        } else {
            showDashboard()
        }
    }

    private var placement: (anchor: NSRect, screen: NSScreen)? {
        guard let button = item.button, let window = button.window, let screen = window.screen else { return nil }
        return (window.convertToScreen(button.convert(button.bounds, to: nil)), screen)
    }

    private func present(_ newPanel: MenuBarPanel) {
        panel = newPanel
        newPanel.delegate = self
        newPanel.makeKeyAndOrderFront(nil)
    }

    private func showDashboard() {
        guard timer != nil, let placement else { return }
#if APP_STORE
        let interval = preferences.intervals.cpu
#else
        let interval = preferences.intervals.processes
#endif
        let view = DashboardPanel(anchor: placement.anchor, screen: placement.screen, options: options,
                                  language: language, thermal: thermal, labels: thermalLabels,
                                  processInterval: interval,
                                  processLimits: preferences.processLimits, fonts: fonts) { [weak self] in
            self?.showSettings()
        }
#if APP_STORE
        view.update(history: history)
#else
        view.update(cpu: previousCPU, ram: previousRAM)
        (view.body as? DashboardView)?.showUpdateReminder(updates.record.status)
#endif
        present(view)
#if !APP_STORE
        startIntervals()
#endif
    }

#if APP_STORE
    func applicationDidBecomeActive(_ notification: Notification) {
        tips?.recover()
    }

    @objc private func showCoffee() {
        closePanel()
        tips?.show(language: language)
    }

    @objc private func openStorePage(_ sender: NSMenuItem) {
        let page = sender === privacy ? "PRIVACY" : "SUPPORT"
        guard let url = URL(string: "https://github.com/boxsheep0/ilinstat/blob/main/docs/\(page).md") else { return }
        NSWorkspace.shared.open(url)
    }
#endif

#if !APP_STORE
    private func refreshUpdates() {
        let status = updates.record.status
        updateItem.title = (status.offeredVersion == nil ? language.updates : language.updateDescription(status)) + "…"
        (panel?.body as? DashboardView)?.showUpdateReminder(status)
        if let view = panel?.body as? UpdatesView {
            view.refresh(language)
            panel?.title = language.updates
        }
    }

    @objc private func showUpdates() {
        guard timer != nil, let placement else { return }
        closePanel()
        let view = UpdatesView(center: updates, language: language)
        let updatePanel = MenuBarPanel(anchor: placement.anchor, screen: placement.screen, body: view)
        updatePanel.title = language.updates
        present(updatePanel)
    }
#endif

    @objc private func showSettings() {
        guard timer != nil, let placement else { return }
        closePanel()
        let view = SettingsView(preferences: preferences) { [weak self] updated in
            self?.apply(updated)
        }
#if !APP_STORE
        view.onUpdates = { [weak self] in self?.showUpdates() }
#endif
        let settingsPanel = MenuBarPanel(anchor: placement.anchor, screen: placement.screen, body: view)
        settingsPanel.title = language.settings
        present(settingsPanel)
    }

    private func apply(_ updated: Preferences) {
        let old = preferences
        preferences = updated
        preferences.save(to: .standard)
        if old.language != updated.language || old.fonts != updated.fonts || old.compactMenuBar != updated.compactMenuBar ||
            old.cpuStyle != updated.cpuStyle || old.ramStyle != updated.ramStyle ||
            old.thermalIcon != updated.thermalIcon || old.personality != updated.personality ||
            old.customThermal != updated.customThermal || old.meterAccents != updated.meterAccents {
            localize()
            panel?.title = language.settings
        }
        if old.intervals != updated.intervals { startIntervals() }
    }

    @objc private func closePanel() { panel?.close() }

    func windowWillClose(_ notification: Notification) {
        guard let closed = notification.object as? MenuBarPanel, panel === closed else { return }
        if let dashboard {
            dashboard.stopSampling()
            schedule.stopProcesses()
            timer?.schedule(deadline: schedule.deadline, leeway: .milliseconds(150))
        }
        panel = nil
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        switch SMAppService.mainApp.status {
        case .enabled: login.state = .on
        case .requiresApproval: login.state = .mixed
        default: login.state = .off
        }
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
