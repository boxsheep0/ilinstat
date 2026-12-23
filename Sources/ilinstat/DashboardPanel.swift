import AppKit

/// Serialize process walks off the main thread. Each panel gets a fresh baseline.
private actor ProcessReader {
    private var sampler = ProcessSampler()
    func sample() -> ProcessRanking? {
        guard !Task.isCancelled else { return nil }
        return sampler.sample()
    }
}

class MenuBarPanel: NSPanel {
    let body: NSView

    override var canBecomeKey: Bool { true }

    init(anchor: NSRect, screen: NSScreen, body: NSView) {
        self.body = body
        let frame = Self.placement(anchor: anchor, visible: screen.visibleFrame, size: body.frame.size)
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
        if body.frame.height > frame.height {
            let scroll = NSScrollView(frame: NSRect(origin: .zero, size: frame.size))
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = true
            scroll.scrollerStyle = .overlay
            scroll.autohidesScrollers = true
            scroll.documentView = body
            content = scroll
        } else {
            content = body
        }

        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: content.bounds)
            glass.style = .regular
            glass.cornerRadius = PanelStyle.radius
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

    override func cancelOperation(_ sender: Any?) { close() }

    // This menu bar app has no Edit menu to route the standard text shortcuts.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let editor = firstResponder as? NSTextView, editor.isFieldEditor,
           event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "a": editor.selectAll(nil)
            case "x": editor.cut(nil)
            case "c": editor.copy(nil)
            case "v": editor.pasteAsPlainText(nil)
            case "z": editor.undoManager?.undo()
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { close() }
    }
}

final class DashboardPanel: MenuBarPanel {
    private let reader = ProcessReader()
    private var sampling: Task<Void, Never>?
    private let dashboard: DashboardView

    init(anchor: NSRect, screen: NSScreen, options: NSMenu, language: AppLanguage,
         thermal: ProcessInfo.ThermalState, labels: ThermalLabels, processInterval: Int,
         fonts: ReadingFonts = ReadingFonts(), onSettings: @escaping () -> Void) {
        dashboard = DashboardView(options: options, language: language, thermal: thermal, labels: labels,
                                  processInterval: processInterval, fonts: fonts, onSettings: onSettings)
        super.init(anchor: anchor, screen: screen, body: dashboard)
    }

    func update(cpu: CPUUsage?, ram: MemoryUsage?) {
        dashboard.update(cpu: cpu, ram: ram)
    }

    func update(thermal: ProcessInfo.ThermalState) {
        dashboard.update(thermal: thermal)
    }

    func sampleProcesses() {
        guard sampling == nil else { return }
        dashboard.sampleWillBegin()
        sampling = Task(priority: .utility) { [weak self, reader] in
            guard let result = await reader.sample(), let self, !Task.isCancelled else { return }
            dashboard.update(processes: result)
            sampling = nil
        }
    }

    func stopSampling() {
        dashboard.closePlayground()
        sampling?.cancel()
        sampling = nil
    }
}
