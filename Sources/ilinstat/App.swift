import AppKit
import ServiceManagement

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let metrics = Metrics()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let login = NSMenuItem(title: "登入時開啟", action: #selector(toggleLogin), keyEquivalent: "")
    private var timer: DispatchSourceTimer?
    private var schedule = SamplingSchedule()
    private var previousCPU: Int?
    private var previousRAM: Int?
    private var thermal = ProcessInfo.processInfo.thermalState

    static func main() {
        let application = NSApplication.shared
        let delegate = App()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        login.target = self
        menu.addItem(login)
        menu.addItem(withTitle: "結束 ilinstat", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        item.button?.font = font
        // Reserve the widest reading so the menu bar never has to reflow.
        let widest = "CPU 100%  RAM 100%  熱況 正常" as NSString
        item.length = ceil(widest.size(withAttributes: [.font: font]).width) + 20

        let events = NSWorkspace.shared.notificationCenter
        events.addObserver(self, selector: #selector(pause), name: NSWorkspace.screensDidSleepNotification, object: nil)
        events.addObserver(self, selector: #selector(resume), name: NSWorkspace.screensDidWakeNotification, object: nil)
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
        timer?.cancel()
        timer = nil
        metrics.reset()
    }

    @objc private func resume() {
        guard timer == nil else { return }
        thermal = ProcessInfo.processInfo.thermalState
        previousCPU = nil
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
        let ram = due.ram ? metrics.ram() : previousRAM
        guard initial || cpu != previousCPU || ram != previousRAM else { return }
        previousCPU = cpu
        previousRAM = ram
        render()
    }

    private func render() {
        item.button?.title = "CPU \(percent(previousCPU))  RAM \(percent(previousRAM))  熱況 \(thermal.label)"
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
