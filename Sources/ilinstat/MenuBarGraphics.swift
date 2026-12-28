import AppKit

/// Keep thermal text in the native button title so that emoji retain their colors.
struct MenuBarGraphics {
    private let font: NSFont
    private let compact: Bool
    private let cpuMeter: UsageMeter
    private let ramMeter: UsageMeter
    private let showCPU: Bool
    private let showRAM: Bool
    private let resting: Bool
    let thermalIcon: Bool
    let hasTitle: Bool
    let accents: Bool
    private static let iconWidth: CGFloat = 19
    private static let height: CGFloat = 18
    private let labelsWidth: CGFloat
    var nativeGap: CGFloat

    init?(preferences: Preferences, font: NSFont, expanded: Bool = false) {
        let cpuStyle: UsageStyle = preferences.onlyWhenNeeded ? .percentage : preferences.cpuStyle
        let ramStyle: UsageStyle = preferences.onlyWhenNeeded ? .percentage : preferences.ramStyle
        resting = preferences.onlyWhenNeeded && !expanded
        showCPU = preferences.showCPU
        showRAM = preferences.showRAM
        thermalIcon = preferences.showThermal && preferences.thermalIcon
        hasTitle = preferences.showThermal && !thermalIcon && !resting
        let hasMeters = (showCPU && cpuStyle != .percentage) || (showRAM && ramStyle != .percentage)
        guard resting || hasMeters || thermalIcon else { return nil }
        self.font = font
        compact = preferences.compactMenuBar
        cpuMeter = UsageMeter(cpuStyle, label: "CPU", font: font)
        ramMeter = UsageMeter(ramStyle, label: "RAM", font: font)
        accents = preferences.meterAccents && hasMeters
        nativeGap = hasTitle ? 2 : 0
        // Ink already spells the metric, including when Compact is on.
        func labelWidth(_ label: String, _ style: UsageStyle) -> CGFloat {
            if preferences.compactMenuBar || style == .ink { return 0 }
            return ceil((label as NSString).size(withAttributes: [.font: font]).width) + MenuBarFormat.labelGap
        }
        labelsWidth = (showCPU ? labelWidth("CPU", cpuStyle) : 0) + (showRAM ? labelWidth("RAM", ramStyle) : 0)
    }

    private func meterWidth(_ meter: UsageMeter, value: Int?) -> CGFloat {
        if meter.style == .percentage {
            let text = MenuBarFormat.percent(value) as NSString
            return ceil(text.size(withAttributes: [.font: font]).width)
        }
        return value == nil ? 6 : meter.width
    }

    func image(cpu: Int?, ram: Int?, thermal: ProcessInfo.ThermalState,
               reaction: MeterReaction = [], dark: Bool = false) -> NSImage {
        if resting { return Self.cat }
        let cpuWidth = showCPU ? meterWidth(cpuMeter, value: cpu) : 0
        let ramWidth = showRAM ? meterWidth(ramMeter, value: ram) : 0
        let gaps = [showCPU, showRAM, thermalIcon || hasTitle].filter { $0 }.count - 1
        let width = labelsWidth + cpuWidth + ramWidth
            + CGFloat(gaps) * MenuBarFormat.itemGap + (thermalIcon ? Self.iconWidth : 0)
        let size = NSSize(width: width - nativeGap, height: Self.height)
        let reversed = accents && dark
        let image = NSImage(size: size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            var right = width
            if thermalIcon {
                right -= Self.iconWidth
                let box = CGRect(x: right, y: 0, width: Self.iconWidth, height: Self.height)
                if reversed { context.beginTransparencyLayer(in: box, auxiliaryInfo: nil) }
                ThermalGlyph.draw(thermal, in: box)
                if reversed {
                    context.setBlendMode(.sourceIn)
                    context.setFillColor(gray: 1, alpha: 1)
                    context.fill(box)
                    context.endTransparencyLayer()
                }
            }
            func draw(_ label: String, _ meter: UsageMeter, _ value: Int?, _ length: CGFloat, left: Bool) {
                if right < width || hasTitle { right -= MenuBarFormat.itemGap }
                if meter.style == .percentage {
                    right = drawText(MenuBarFormat.percent(value), endingAt: right, dark: reversed)
                } else {
                    right -= length
                    let frame = CGRect(x: right, y: 1, width: length, height: 16)
                    // One drop per pair, or on the lone eye in a mixed layout.
                    let sweat = thermal == .critical && (!left || !showRAM || ramMeter.style != .catEyes)
                    meter.draw(value, in: frame, context: context, left: left, sweat: sweat,
                               reacting: reaction.contains(left ? .cpu : .ram), accents: accents, dark: reversed)
                }
                if !compact && meter.style != .ink {
                    right = drawText(label, endingAt: right - MenuBarFormat.labelGap, dark: reversed)
                }
            }
            if showRAM { draw("RAM", ramMeter, ram, ramWidth, left: false) }
            if showCPU { draw("CPU", cpuMeter, cpu, cpuWidth, left: true) }
            return true
        }
        image.isTemplate = !accents
        return image
    }

    // Resting cat, drawn once. Cutouts stay legible in light and dark menu bars.
    private static let cat: NSImage = {
        let image = NSImage(size: NSSize(width: 19, height: 18), flipped: false) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.saveGState()
            defer { c.restoreGState() }
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            c.setFillColor(gray: 0, alpha: 1)
            c.addEllipse(in: CGRect(x: 0, y: 1, width: 19, height: 13))
            c.fillPath()
            for x in [1.0, 18.0] {
                c.move(to: CGPoint(x: x, y: 8))
                c.addLine(to: CGPoint(x: x, y: 17))
                c.addLine(to: CGPoint(x: 9.5, y: 11))
                c.fillPath()
            }
            c.setBlendMode(.clear)
            c.setLineCap(.round)
            c.setLineWidth(1.5)
            for x in [5.0, 14.0] {
                c.move(to: CGPoint(x: x - 1.55, y: 8.5))
                c.addQuadCurve(to: CGPoint(x: x + 1.55, y: 8.5), control: CGPoint(x: x, y: 6.5))
                c.strokePath()
            }
            c.fillEllipse(in: CGRect(x: 8.5, y: 5.25, width: 2, height: 1.6))
            c.endTransparencyLayer()
            return true
        }
        image.isTemplate = true
        return image
    }()

    private func drawText(_ text: String, endingAt right: CGFloat, dark: Bool) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: dark ? NSColor.white : NSColor.black
        ]
        let string = text as NSString
        let bounds = string.size(withAttributes: attributes)
        let x = right - ceil(bounds.width)
        string.draw(at: CGPoint(x: x, y: floor((Self.height - bounds.height) / 2)), withAttributes: attributes)
        return x
    }
}

/// The dashboard and menu bar show the same four states, even on macOS 13.
enum ThermalGlyph {
    static func image(for state: ProcessInfo.ThermalState) -> NSImage {
        let icon = NSImage(size: NSSize(width: 23, height: 22), flipped: false) { frame in
            draw(state, in: frame)
            return true
        }
        icon.isTemplate = true
        return icon
    }

    static func draw(_ state: ProcessInfo.ThermalState, in frame: CGRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: frame.minX, y: frame.minY)
        context.scaleBy(x: frame.width / 19, y: frame.height / 18)
        let thermalFrame = CGRect(x: 0, y: 0, width: 19, height: 18)
        func symbol(_ name: String, in rect: CGRect) {
            let config = NSImage.SymbolConfiguration(pointSize: 24, weight: .semibold)
            guard let icon = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                    .withSymbolConfiguration(config) else {
                ("?" as NSString).draw(at: rect.origin, withAttributes: [.foregroundColor: NSColor.black])
                return
            }
            let scale = min(rect.width / icon.size.width, rect.height / icon.size.height)
            let w = icon.size.width * scale, h = icon.size.height * scale
            icon.draw(in: CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h))
        }
        switch state {
        case .nominal: symbol("wind", in: thermalFrame)
        case .fair:
            // Draw rising heat directly so the same icon is available on macOS 13.
            let waves = NSBezierPath()
            waves.lineWidth = 1.7
            waves.lineCapStyle = .round
            for offset: CGFloat in [-5, 0, 5] {
                let x = thermalFrame.midX + offset
                waves.move(to: CGPoint(x: x, y: 2.5))
                waves.curve(to: CGPoint(x: x, y: 15.5), controlPoint1: CGPoint(x: x + 4, y: 8),
                            controlPoint2: CGPoint(x: x - 4, y: 10))
            }
            NSColor.black.setStroke()
            waves.stroke()
        case .serious: symbol("flame", in: thermalFrame)
        case .critical:
            let x = thermalFrame.minX
            symbol("flame.fill", in: CGRect(x: x, y: 0, width: 12, height: 18))
            symbol("flame.fill", in: CGRect(x: x + 12, y: 1, width: 7, height: 11))
        @unknown default: symbol("questionmark", in: thermalFrame)
        }
    }
}
