import AppKit

/// Serialize process walks off the main thread. Each panel gets a fresh baseline.
private actor ProcessReader {
    private var sampler = ProcessSampler()
    func sample() -> ProcessRanking? {
        guard !Task.isCancelled else { return nil }
        return sampler.sample()
    }
}

final class DashboardPanel: NSPanel {
    private let reader = ProcessReader()
    private var sampling: Task<Void, Never>?
    private let dashboard: DashboardView

    override var canBecomeKey: Bool { true }

    init(anchor: NSRect, screen: NSScreen, options: NSMenu) {
        dashboard = DashboardView(options: options)
        let frame = Self.placement(anchor: anchor, visible: screen.visibleFrame, size: dashboard.frame.size)
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "ilinstat"
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        level = .popUpMenu
        collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary]

        let content: NSView
        if dashboard.frame.height > frame.height {
            let scroll = NSScrollView(frame: NSRect(origin: .zero, size: frame.size))
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = true
            scroll.scrollerStyle = .overlay
            scroll.autohidesScrollers = true
            scroll.documentView = dashboard
            content = scroll
        } else {
            content = dashboard
        }

        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: content.bounds)
            glass.style = .regular
            glass.cornerRadius = 22
            glass.contentView = content
            contentView = glass
        } else {
            let effect = NSVisualEffectView(frame: content.bounds)
            effect.material = .popover
            effect.blendingMode = .behindWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = 14
            effect.layer?.masksToBounds = true
            effect.addSubview(content)
            contentView = effect
        }
    }

    static func placement(anchor: NSRect, visible: NSRect, size: NSSize) -> NSRect {
        let x = min(max(anchor.midX - size.width / 2, visible.minX + 6), visible.maxX - size.width - 6)
        let top = min(visible.maxY, anchor.minY) - 5
        let height = min(size.height, top - visible.minY - 6)
        return NSRect(x: x.rounded(), y: top - height, width: size.width, height: height)
    }

    func update(cpu: CPUUsage?, ram: MemoryUsage?) {
        dashboard.update(cpu: cpu, ram: ram)
    }

    func sampleProcesses() {
        guard sampling == nil else { return }
        sampling = Task(priority: .utility) { [weak self, reader] in
            guard let result = await reader.sample(), let self, !Task.isCancelled else { return }
            dashboard.update(processes: result)
            sampling = nil
        }
    }

    func stopSampling() {
        sampling?.cancel()
        sampling = nil
    }

    override func cancelOperation(_ sender: Any?) { close() }

    override func resignKey() {
        super.resignKey()
        if isVisible { close() }
    }
}
