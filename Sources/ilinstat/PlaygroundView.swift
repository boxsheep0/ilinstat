import AppKit

/// Lives inside the existing dashboard window. Changing games never opens
/// a second process sampler, and only the visible game gets new readings.
final class PlaygroundView: NSView {
    private let language: AppLanguage
    private let interval: Int
    private let onBack: () -> Void
    private let tabs: NSSegmentedControl
    private var thermal: ProcessInfo.ThermalState
    private var ranking: ProcessRanking?
    private var sampling: Bool
    private var page: NSView?
    override var isFlipped: Bool { true }

    init(frame: NSRect, language: AppLanguage, interval: Int, thermal: ProcessInfo.ThermalState,
         ranking: ProcessRanking?, sampling: Bool, onBack: @escaping () -> Void) {
        self.language = language
        self.interval = interval
        self.thermal = thermal
        self.ranking = ranking
        self.sampling = sampling
        self.onBack = onBack
        let names = [language.text("Café", "蘋記冰室", "苹记冰室"),
                     language.text("CPU Cup", "跑碼地", "跑马地"),
                     language.text("Quintet", "五重奏")]
        tabs = NSSegmentedControl(labels: names, trackingMode: .selectOne, target: nil, action: nil)
        super.init(frame: frame)
        let back = NSButton(image: NSImage(systemSymbolName: "chevron.left", accessibilityDescription: language.dashboard)!,
                            target: self, action: #selector(goBack))
        back.identifier = .init("playgroundBack")
        back.toolTip = language.dashboard
        back.setAccessibilityLabel(language.dashboard)
        back.usePanelStyle(circular: true)
        back.frame = NSRect(x: 14, y: 13, width: 36, height: 36)
        addSubview(back)

        tabs.identifier = .init("playgroundTabs")
        tabs.setAccessibilityLabel(language.playground)
        tabs.controlSize = .large
        if #available(macOS 26.0, *) { tabs.borderShape = .capsule }
        tabs.segmentDistribution = .fillEqually
        tabs.frame = NSRect(x: 60, y: 13, width: bounds.width - 74, height: 36)
        tabs.target = self
        tabs.action = #selector(selectPage)
        tabs.selectedSegment = 0
        addSubview(tabs)
        selectPage()
    }

    required init?(coder: NSCoder) { nil }

    @objc private func goBack() { onBack() }

    @objc private func selectPage() {
        stop()
        let view: NSView
        switch tabs.selectedSegment {
        case 1:
            let cup = CupView(language: language, interval: interval)
            cup.update(cpu: ranking?.cpu)
            if sampling { cup.sampleWillBegin() }
            view = cup
        case 2:
            let music = QuintetView(language: language)
            if let ranking { music.update(ram: ranking.ram) }
            view = music
        default:
            let cafe = CafeView(language: language)
            cafe.update(thermal: thermal, ranking: ranking)
            view = cafe
        }
        view.setFrameOrigin(NSPoint(x: PanelStyle.inset, y: 60))
        addSubview(view)
        page = view
    }

    func update(thermal: ProcessInfo.ThermalState) {
        self.thermal = thermal
        (page as? CafeView)?.update(thermal: thermal, ranking: ranking)
    }

    func sampleWillBegin() {
        sampling = true
        (page as? CupView)?.sampleWillBegin()
    }

    func update(processes: ProcessRanking) {
        sampling = false
        ranking = processes
        (page as? CafeView)?.update(thermal: thermal, ranking: processes)
        (page as? CupView)?.update(cpu: processes.cpu)
        (page as? QuintetView)?.update(ram: processes.ram)
    }

    func stop() {
        (page as? CupView)?.stop()
        (page as? QuintetView)?.stop()
        page?.removeFromSuperview()
        page = nil
    }
}
