import AppKit

enum MemoryPressure: Equatable {
    case unknown, normal, warning, critical

    init(event: DispatchSource.MemoryPressureEvent) {
        switch event {
        case .normal: self = .normal
        case .warning: self = .warning
        case .critical: self = .critical
        default: self = .unknown
        }
    }

    var color: NSColor {
        switch self {
        case .unknown: .tertiaryLabelColor
        case .normal: .systemGreen
        case .warning: .systemOrange
        case .critical: .systemRed
        }
    }

    func label(_ language: AppLanguage) -> String {
        switch self {
        case .unknown: language.text("Unknown", "未知")
        case .normal: language.text("Normal", "正常")
        case .warning: language.text("Warning", "偏高")
        case .critical: language.text("Critical", "嚴重", "严重")
        }
    }
}

/// A change notification isn't a current reading. Wait for an actual signal
/// when the platform has no initial value. RAM occupancy is not a proxy.
@MainActor
final class MemoryPressureMonitor: NSObject {
    private var source: DispatchSourceMemoryPressure?
    private var last: MemoryPressure = .unknown
    var onChange: ((MemoryPressure) -> Void)?

    override init() {
        super.init()
        let events = NSWorkspace.shared.notificationCenter
        events.addObserver(self, selector: #selector(stop), name: NSWorkspace.screensDidSleepNotification, object: nil)
        events.addObserver(self, selector: #selector(start), name: NSWorkspace.screensDidWakeNotification, object: nil)
        start()
    }

    var level: MemoryPressure {
        #if !APP_STORE
        // On macOS the kernel's pressure snapshot uses Dispatch event values.
        // A blocked or absent key falls back to the last observed transition.
        var value: Int32 = 0
        var size = MemoryLayout.size(ofValue: value)
        if source != nil, sysctlbyname("kern.memorystatus_vm_pressure_level", &value, &size, nil, 0) == 0,
           size == MemoryLayout.size(ofValue: value), value > 0 {
            return MemoryPressure(event: .init(rawValue: UInt(value)))
        }
        #endif
        return last
    }

    @objc private func stop() {
        source?.cancel()
        source = nil
        last = .unknown
    }

    @objc private func start() {
        guard source == nil else { return }
        let next = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical], queue: .main)
        source = next
        next.setEventHandler { [weak self] in
            guard let self, let source = self.source else { return }
            self.last = MemoryPressure(event: source.data)
            self.onChange?(self.level)
        }
        next.activate()
    }
}
