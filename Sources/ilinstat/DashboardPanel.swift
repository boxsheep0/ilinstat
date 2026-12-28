import AppKit

class MenuBarPanel: NSPanel {
    let body: NSView
    var pinned = false {
        didSet {
            // These two modes are mutually exclusive. Change them atomically.
            var behavior = collectionBehavior
            behavior.subtract([.moveToActiveSpace, .canJoinAllSpaces])
            behavior.insert(pinned ? .canJoinAllSpaces : .moveToActiveSpace)
            collectionBehavior = behavior
        }
    }
    var sharingReceipt = false
    private let initialFrame: NSRect

    override var canBecomeKey: Bool { true }

    init(anchor: NSRect, screen: NSScreen, body: NSView) {
        self.body = body
        initialFrame = Self.placement(anchor: anchor, visible: screen.visibleFrame, size: body.frame.size)
        super.init(contentRect: initialFrame, styleMask: [.borderless, .nonactivatingPanel],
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
        content.autoresizingMask = [.width, .height]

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

    // The dashboard is the tallest page. Keep its top edge pinned when switching
    // to a smaller page, even when both pages exceed the available screen height.
    func fitBody(height: CGFloat) {
        var target = initialFrame
        target.size.height = min(height, initialFrame.height)
        target.origin.y = initialFrame.maxY - target.height
        if frame != target { setFrame(target, display: isVisible) }
        body.setFrameSize(NSSize(width: target.width, height: height))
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
        if isVisible && !pinned && !sharingReceipt { close() }
    }
}

final class DashboardPanel: MenuBarPanel {
    #if !APP_STORE
    private let reader: ProcessReader
    var onProcessSample: ((ProcessRanking) -> Void)?
    private var sampling: Task<Void, Never>?
    #endif
    private let dashboard: DashboardView
    var makeHistoryView: ((Bool, @escaping () -> Void) -> NSView)? {
        get { dashboard.makeHistoryView }
        set { dashboard.makeHistoryView = newValue }
    }
    var historyView: NSView? { dashboard.historyView }
    var configurePlayground: ((PlaygroundView) -> Void)? {
        get { dashboard.configurePlayground }
        set { dashboard.configurePlayground = newValue }
    }

    init(anchor: NSRect, screen: NSScreen, options: NSMenu, language: AppLanguage,
         thermal: ProcessInfo.ThermalState, labels: ThermalLabels, processInterval: Int,
         processLimits: ProcessLimits = ProcessLimits(), fonts: ReadingFonts = ReadingFonts(),
         groupByApp: Bool = true, onSettings: @escaping () -> Void) {
        #if !APP_STORE
        reader = ProcessReader(limits: processLimits, groupByApp: groupByApp)
        #endif
        dashboard = DashboardView(options: options, language: language, thermal: thermal, labels: labels,
                                  processInterval: processInterval, processLimits: processLimits,
                                  fonts: fonts, onSettings: onSettings)
        super.init(anchor: anchor, screen: screen, body: dashboard)
    }

    func update(pressure: MemoryPressure) {
        dashboard.update(pressure: pressure)
    }

    func update(thermal: ProcessInfo.ThermalState) {
        dashboard.update(thermal: thermal)
    }

    #if APP_STORE
    func update(history: StoreHistory) {
        dashboard.update(history: history)
    }
    #else
    func update(cpu: CPUUsage?, ram: MemoryUsage?) {
        dashboard.update(cpu: cpu, ram: ram)
    }

    func sampleProcesses() {
        guard sampling == nil else { return }
        dashboard.sampleWillBegin()
        sampling = Task(priority: .utility) { [weak self, reader] in
            guard let result = await reader.sample(), let self, !Task.isCancelled else { return }
            onProcessSample?(result)
            dashboard.update(processes: result)
            sampling = nil
        }
    }
    #endif

    func stopSampling() {
        dashboard.closePlayground()
        #if !APP_STORE
        sampling?.cancel()
        sampling = nil
        #endif
    }
}
