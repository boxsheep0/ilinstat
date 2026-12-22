import AppKit
import ServiceManagement

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let metrics = Metrics()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let login = NSMenuItem(title: "登入時開啟", action: #selector(toggleLogin), keyEquivalent: "")
    private let options = NSMenu()
    private var dashboard: DashboardPanel?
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
        options.delegate = self
        login.target = self
        options.addItem(login)
        options.addItem(withTitle: "結束 ilinstat", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.button?.target = self
        item.button?.action = #selector(statusClicked)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        item.button?.font = font
        // Reserve the widest reading so the menu bar never has to reflow.
        let widest = "CPU 100%  RAM 100%  熱況 正常" as NSString
        item.length = ceil(widest.size(withAttributes: [.font: font]).width) + 20

        let events = NSWorkspace.shared.notificationCenter
        events.addObserver(self, selector: #selector(pause), name: NSWorkspace.screensDidSleepNotification, object: nil)
        events.addObserver(self, selector: #selector(resume), name: NSWorkspace.screensDidWakeNotification, object: nil)
        events.addObserver(self, selector: #selector(closeDashboard), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(closeDashboard),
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
                guard let button = self.item.button else { return }
                let status = SMAppService.mainApp.status
                let fits = button.bounds.width >= (button.cell?.cellSize.width ?? 0)
                let report = "\(button.title) | fits=\(fits) | login=\(status == .enabled)\n"
                FileHandle.standardOutput.write(Data(report.utf8))
            }
        }
    }

    @objc private func pause() {
        closeDashboard()
        timer?.cancel()
        timer = nil
        metrics.reset()
    }

    @objc private func resume() {
        guard timer == nil else { return }
        thermal = ProcessInfo.processInfo.thermalState
        previousCPU = nil
        previousRAM = nil
        schedule = SamplingSchedule()
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.setEventHandler { [weak self] in self?.sample() }
        timer = source
        sample(initial: true)
        source.activate()
    }

    @objc nonisolated private func thermalChanged() {
        DispatchQueue.main.async {
            guard self.timer != nil else { return }
            self.thermal = ProcessInfo.processInfo.thermalState
            self.render()
        }
    }

    // Figure spaces keep the labels still as the number of digits changes.
    private func percent(_ value: Int?) -> String {
        guard let value else { return "  –%" }
        return (value < 10 ? "  " : value < 100 ? " " : "") + String(value) + "%"
    }

    private func sample(initial: Bool = false) {
        guard let timer else { return }
        let due = schedule.due()
        timer.schedule(deadline: schedule.deadline, leeway: .milliseconds(150))
        let cpu = due.cpu ? (metrics.cpu() ?? previousCPU) : previousCPU
        let ram = due.ram ? (metrics.ram() ?? previousRAM) : previousRAM
        let changed = cpu?.percent != previousCPU?.percent || ram?.percent != previousRAM?.percent
        previousCPU = cpu
        previousRAM = ram
        if initial || changed { render() }
        dashboard?.update(cpu: cpu, ram: ram)
        if due.cpu { dashboard?.sampleProcesses() }
    }

    private func render() {
        item.button?.title = "CPU \(percent(previousCPU?.percent))  RAM \(percent(previousRAM?.percent))  熱況 \(thermal.label)"
    }

    @objc private func statusClicked(_ button: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            closeDashboard()
            options.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
            return
        }
        if dashboard != nil {
            closeDashboard()
            return
        }
        guard let timer, let window = button.window, let screen = window.screen else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let panel = DashboardPanel(anchor: anchor, screen: screen, options: options)
        dashboard = panel
        panel.delegate = self
        panel.update(cpu: previousCPU, ram: previousRAM)
        panel.makeKeyAndOrderFront(nil)

        // Start both CPU intervals together. Keep the last menu reading during warm-up.
        _ = metrics.cpu()
        panel.sampleProcesses()
        schedule = SamplingSchedule(start: .now() + .milliseconds(650))
        timer.schedule(deadline: schedule.deadline)
    }

    @objc private func closeDashboard() {
        dashboard?.close()
    }

    func windowWillClose(_ notification: Notification) {
        dashboard?.stopSampling()
        dashboard = nil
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
