import AppKit
import ServiceManagement

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let metrics = Metrics()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var preferences = Preferences(defaults: .standard)
    private var offerPreset = false
    private var demand = MenuDemand()
    private lazy var timeline = ActivityTimeline(defaults: .standard)
    private lazy var pressure = MemoryPressureMonitor()
    private var screenAsleep = false
    private var macAsleep = false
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
    private var backgroundReader: ProcessReader?
    private var backgroundScan: Task<Void, Never>?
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
        offerPreset = PresetWelcome.shouldOffer(in: .standard)
        options.delegate = self
        pressure.onChange = { [weak self] in self?.dashboard?.update(pressure: $0) }
        settings.target = self
        login.target = self
        options.addItem(settings)
#if !APP_STORE
        timeline.recordsProcesses = preferences.recordProcessHistory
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
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification] {
            events.addObserver(self, selector: #selector(powerChanged(_:)), name: name, object: nil)
        }
        events.addObserver(self, selector: #selector(spaceChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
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

    func applicationWillTerminate(_ notification: Notification) {
        pause()
    }

    @objc private func powerChanged(_ notification: Notification) {
        switch notification.name {
        case NSWorkspace.screensDidSleepNotification: screenAsleep = true
        case NSWorkspace.screensDidWakeNotification: screenAsleep = false
        case NSWorkspace.willSleepNotification: macAsleep = true
        case NSWorkspace.didWakeNotification: macAsleep = false
        default: return
        }
        if screenAsleep || macAsleep { pause() } else { resume() }
    }

    private func pause() {
        guard let timer else { return }
        timer.cancel()
        self.timer = nil
#if !APP_STORE
        cancelBackgroundScan()
#endif
        closePanel()
        finishReaction?.cancel()
        finishReaction = nil
        demand = MenuDemand()
        timeline.suspend()
        metrics.reset()
    }

    private func resume() {
        guard timer == nil else { return }
        motion = MeterMotion()
        thermal = ProcessInfo.processInfo.thermalState
        previousCPU = nil
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.setEventHandler { [weak self] in self?.sample() }
        timer = source
        previousRAM = metrics.ram()
        timeline.record(ram: previousRAM, thermal: thermal)
#if APP_STORE
        history.append(ram: previousRAM)
#endif
        configureMenu()
        startIntervals()
        source.activate()
    }

    @objc nonisolated private func thermalChanged() {
        DispatchQueue.main.async {
            guard self.timer != nil else { return }
            self.thermal = ProcessInfo.processInfo.thermalState
            self.timeline.record(thermal: self.thermal)
            self.render()
            self.dashboard?.update(thermal: self.thermal)
        }
    }

    // Obtain the second CPU reading promptly, even for a one-minute interval.
    private func startIntervals() {
        guard let timer else { return }
        _ = metrics.cpu()
        schedule = SamplingSchedule(start: .now() + .milliseconds(650), intervals: preferences.intervals)
#if !APP_STORE
        configureProcessSampling()
#endif
        timer.schedule(deadline: schedule.deadline)
    }

#if !APP_STORE
    private func cancelBackgroundScan() {
        backgroundScan?.cancel()
        backgroundScan = nil
        backgroundReader = nil
    }

    private func configureProcessSampling() {
        cancelBackgroundScan()
        schedule.stopProcesses()
        guard let timer else { return }
        if let dashboard {
            dashboard.sampleProcesses()
            schedule.startProcesses(at: .now() + .milliseconds(650), every: preferences.intervals.processes)
        } else if preferences.recordProcessHistory {
            backgroundReader = ProcessReader(limits: ProcessLimits(), groupByApp: false)
            // A short panel visit shouldn't trigger another full walk on close.
            schedule.startProcesses(at: .now() + .seconds(15), every: 15)
        }
        timer.schedule(deadline: schedule.deadline, leeway: .milliseconds(150))
    }

    private func sampleProcesses() {
        if let dashboard {
            dashboard.sampleProcesses()
            return
        }
        guard let reader = backgroundReader, backgroundScan == nil else { return }
        backgroundScan = Task(priority: .utility) { [weak self] in
            let result = await reader.sample()
            // Actor identity distinguishes a new opt-in from a stale, cancelled request.
            guard let self, !Task.isCancelled, self.backgroundReader === reader,
                  self.timer != nil, self.dashboard == nil else { return }
            self.backgroundScan = nil
            if let result { self.recordLeaders(result) }
        }
    }

    private func recordLeaders(_ ranking: ProcessRanking) {
        guard preferences.recordProcessHistory, timer != nil else { return }
        timeline.recordLeaders(cpu: ranking.leadingCPU, ram: ranking.leadingRAM, at: ranking.sampledAt)
    }
#endif

    private func sample() {
        guard let timer else { return }
        let due = schedule.due()
        defer { timer.schedule(deadline: schedule.deadline, leeway: .milliseconds(150)) }
#if !APP_STORE
        if due.processes { sampleProcesses() }
#endif
        guard due.cpu || due.ram else { return }
        let newCPU = due.cpu ? metrics.cpu() : nil
        let newRAM = due.ram ? metrics.ram() : nil
        timeline.record(cpu: newCPU, ram: newRAM, thermal: thermal)
        let cpu = newCPU ?? previousCPU
        if due.cpu && cpu == nil { schedule.retryFirstCPU() }
        let ram = newRAM ?? previousRAM
        let changed = cpu?.percent != previousCPU?.percent || ram?.percent != previousRAM?.percent
        var reaction: MeterReaction = []
        if !preferences.onlyWhenNeeded, preferences.cpuStyle == .catEyes || preferences.ramStyle == .catEyes ||
            preferences.cpuStyle == .officeWorker || preferences.ramStyle == .officeWorker {
            reaction = motion.sample(preferences: preferences, oldCPU: previousCPU?.percent, cpu: cpu?.percent,
                                     oldRAM: previousRAM?.percent, ram: ram?.percent,
                                     reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
        previousCPU = cpu
        previousRAM = ram
        if due.cpu && preferences.onlyWhenNeeded && demand.observe(cpu: newCPU?.percent) {
            configureMenu()
        } else if changed {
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
        MenuBarFormat(language: language, compact: preferences.compactMenuBar, labels: thermalLabels,
                      showCPU: preferences.showCPU, showRAM: preferences.showRAM, showThermal: preferences.showThermal)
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
        thermalLabels = preferences.personality.labels(in: language, custom: preferences.customThermal)
        configureMenu()
    }

    private func configureMenu() {
        let font = fonts.menuLatin
        graphics = MenuBarGraphics(preferences: preferences, font: font, expanded: demand.expanded)
        if let button = item.button {
            button.font = font
            button.title = ""
            button.image = nil
            button.imagePosition = graphics == nil ? .noImage : (graphics?.hasTitle == true ? .imageLeft : .imageOnly)
            button.imageScaling = .scaleNone
        }
        render()
        if let button = item.button, let cell = button.cell, let layout = graphics, layout.hasTitle {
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
        if offerPreset {
            offerPreset = false
            PresetWelcome.dismiss(in: .standard)
            let presets = PresetView(preferences: preferences) { [weak self] choice in
                guard let self else { return }
                self.closePanel()
                if let choice { self.apply(choice) }
                self.showDashboard()
            }
            present(MenuBarPanel(anchor: placement.anchor, screen: placement.screen, body: presets))
            return
        }
#if APP_STORE
        let interval = preferences.intervals.cpu
#else
        let interval = preferences.intervals.processes
#endif
        let view = DashboardPanel(anchor: placement.anchor, screen: placement.screen, options: options,
                                  language: language, thermal: thermal, labels: thermalLabels,
                                  processInterval: interval,
                                  processLimits: preferences.processLimits, fonts: fonts,
                                  groupByApp: preferences.groupByApp) { [weak self] in
            self?.showSettings()
        }
        view.update(pressure: pressure.level)
        view.makeHistoryView = { [timeline, language] cpu, back in
            HistoryDetailView(cpu: cpu, language: language, timeline: timeline, onBack: back)
        }
        view.configurePlayground = { [timeline] playground in playground.timeline = timeline }
#if APP_STORE
        view.update(history: history)
#else
        view.onProcessSample = { [weak self, weak view] ranking in
            guard let self, let view, self.dashboard === view else { return }
            self.recordLeaders(ranking)
        }
        view.update(cpu: previousCPU, ram: previousRAM)
        (view.body as? DashboardView)?.showUpdateReminder(updates.record.status)
#endif
        present(view)
#if !APP_STORE
        configureProcessSampling()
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
        if offerPreset {
            offerPreset = false
            PresetWelcome.dismiss(in: .standard)
        }
        if old.onlyWhenNeeded != updated.onlyWhenNeeded { demand = MenuDemand() }
        if old.language != updated.language || old.fonts != updated.fonts || old.compactMenuBar != updated.compactMenuBar ||
            old.cpuStyle != updated.cpuStyle || old.ramStyle != updated.ramStyle ||
            old.showCPU != updated.showCPU || old.showRAM != updated.showRAM ||
            old.showThermal != updated.showThermal || old.onlyWhenNeeded != updated.onlyWhenNeeded ||
            old.thermalIcon != updated.thermalIcon || old.personality != updated.personality ||
            old.customThermal != updated.customThermal || old.meterAccents != updated.meterAccents {
            localize()
            panel?.title = language.settings
        }
#if !APP_STORE
        if old.recordProcessHistory != updated.recordProcessHistory {
            timeline.recordsProcesses = updated.recordProcessHistory
            configureProcessSampling()
        }
#endif
        if old.intervals.cpu != updated.intervals.cpu || old.intervals.ram != updated.intervals.ram {
            startIntervals()
        }
    }

    @objc private func spaceChanged() {
        if dashboard?.pinned != true { closePanel() }
    }

    @objc private func closePanel() { panel?.close() }

    func windowWillClose(_ notification: Notification) {
        guard let closed = notification.object as? MenuBarPanel, panel === closed else { return }
        panel = nil
        if let dashboard = closed as? DashboardPanel {
            dashboard.stopSampling()
#if !APP_STORE
            configureProcessSampling()
#endif
        }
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
