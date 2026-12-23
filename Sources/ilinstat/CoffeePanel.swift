#if APP_STORE
import AppKit
import StoreKit

extension AppLanguage {
    var coffee: String { text("Buy me a coffee", "請我喝咖啡", "请我喝咖啡") }

    func cup(_ product: Product) -> String {
        switch product.id.split(separator: ".").last {
        case "small": text("Small", "小杯")
        case "medium": text("Medium", "中杯")
        case "large": text("Large", "大杯")
        default: product.displayName
        }
    }
}

/// Separate from the transient dashboard so Apple's confirmation sheet can
/// take focus. The only entry points are the user's menu and button clicks.
@MainActor
final class CoffeePanel: NSObject {
    private lazy var store = CoffeeStore { [weak self] in
        guard let self, self.panel?.isVisible == true, !self.working else { return }
        self.thank()
    }
    private var language = AppLanguage.english
    private var panel: NSPanel?
    private var working = false
    private var products: [Product] = []

    override init() {
        super.init()
        _ = store
    }

    func recover() {
        Task { await store.recover() }
    }

    private func thank() {
        products = []
        display(language.text("Thanks for the coffee!", "多謝你請我喝咖啡！", "谢谢你请我喝咖啡！"))
    }

    func show(language: AppLanguage) {
        recover()
        if let panel, panel.isVisible || working {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        self.language = language
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 344, height: 272),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.title = language.coffee
        window.center()
        panel = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        load()
    }

    @objc private func load() {
        guard !working else { return }
        working = true
        products = []
        display(language.text("Loading prices…", "正在載入價格…", "正在载入价格…"))
        Task {
            defer { working = false }
            products = (try? await store.products()) ?? []
            if products.isEmpty {
                display(language.text("Prices unavailable.", "暫時未能取得價格。", "暂时无法获取价格。"), retry: true)
            } else {
                display(language.text("One-time tip. All features are free.", "一次性打賞，所有功能免費。", "一次性打赏，所有功能免费。"))
            }
        }
    }

    @objc private func buy(_ sender: NSButton) {
        guard !working, products.indices.contains(sender.tag) else { return }
        working = true
        let product = products[sender.tag]
        products = []
        display(language.text("Waiting for the App Store…", "正在等候 App Store…", "正在等待 App Store…"))
        Task {
            defer { working = false }
            do {
                switch try await store.purchase(product) {
                case .thanks: thank()
                case .cancelled: panel?.close()
                case .pending: display(language.text("Waiting for approval.", "等候批准。", "等待批准。"))
                }
            } catch {
                display(language.text("Couldn’t confirm the tip.", "未能確認打賞。", "未能确认打赏。"), retry: true)
            }
        }
    }

    private func display(_ message: String, retry: Bool = false) {
        guard let window = panel, let content = window.contentView else { return }
        content.subviews.forEach { $0.removeFromSuperview() }
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 10
        stack.alignment = .centerX
        let icon = NSImageView(image: NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)!)
        icon.symbolConfiguration = .init(pointSize: 30, weight: .regular)
        icon.contentTintColor = .systemBrown
        stack.addArrangedSubview(icon)
        let label = NSTextField(wrappingLabelWithString: message)
        label.alignment = .center
        label.font = .systemFont(ofSize: 13)
        label.preferredMaxLayoutWidth = 312
        stack.addArrangedSubview(label)
        func add(_ title: String, _ action: Selector, tag: Int = 0) {
            let button = NSButton(title: title, target: self, action: action)
            button.tag = tag
            button.usePanelStyle()
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 252).isActive = true
            stack.addArrangedSubview(button)
        }
        for (index, product) in products.enumerated() {
            add(language.cup(product) + "   ·   " + product.displayPrice, #selector(buy), tag: index)
        }
        if retry { add(language.text("Retry", "重試", "重试"), #selector(load)) }
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
                                     stack.centerYAnchor.constraint(equalTo: content.centerYAnchor)])
        label.setAccessibilityLabel(message)
        NSAccessibility.post(element: label, notification: .valueChanged)
    }
}
#endif
