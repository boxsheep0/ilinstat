import AppKit

/// One template image lets the system tint text, meters and symbols together.
/// Measure the slots only when the user changes their display settings.
struct MenuBarGraphics {
    private let font: NSFont
    private let language: AppLanguage
    private let compact: Bool
    private let cpuStyle: UsageStyle
    private let ramStyle: UsageStyle
    private let thermalIcon: Bool
    private let cpuFrame, ramFrame, thermalFrame: CGRect
    let size: NSSize

    init?(preferences: Preferences, language: AppLanguage, font: NSFont) {
        guard preferences.cpuStyle != .percentage || preferences.ramStyle != .percentage
                || preferences.thermalIcon else { return nil }
        self.font = font
        self.language = language
        compact = preferences.compactMenuBar
        cpuStyle = preferences.cpuStyle
        ramStyle = preferences.ramStyle
        thermalIcon = preferences.thermalIcon

        func width(_ text: String) -> CGFloat {
            ceil((text as NSString).size(withAttributes: [.font: font]).width)
        }
        var x: CGFloat = 0
        func meter(_ label: String, style: UsageStyle) -> CGRect {
            if !preferences.compactMenuBar { x += width(label) + 4 }
            let length: CGFloat = switch style {
            case .percentage: width("100%")
            case .ring: 16
            case .verticalBar: 8
            case .horizontalBar: 28
            }
            let frame = CGRect(x: x, y: 1, width: length, height: 16)
            x = frame.maxX + 8
            return frame
        }
        cpuFrame = meter("CPU", style: cpuStyle)
        ramFrame = meter("RAM", style: ramStyle)
        let thermalWidth = thermalIcon ? 19 : MenuBarFormat.states.reduce(0) {
            max($0, width(language.thermalLabel($1)))
        }
        thermalFrame = CGRect(x: x, y: 0, width: thermalWidth, height: 18)
        size = NSSize(width: thermalFrame.maxX, height: 18)
    }

    func image(cpu: Int?, ram: Int?, thermal: ProcessInfo.ThermalState) -> NSImage {
        let image = NSImage(size: size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            if !compact {
                drawText("CPU", endingAt: cpuFrame.minX - 4)
                drawText("RAM", endingAt: ramFrame.minX - 4)
            }
            drawMeter(cpuStyle, value: cpu, in: cpuFrame, context: context)
            drawMeter(ramStyle, value: ram, in: ramFrame, context: context)
            if thermalIcon {
                drawThermal(thermal)
            } else {
                drawText(language.thermalLabel(thermal), startingAt: thermalFrame.minX)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private func drawText(_ text: String, startingAt left: CGFloat = 0, endingAt right: CGFloat? = nil) {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let string = text as NSString
        let bounds = string.size(withAttributes: attributes)
        let x = right.map { $0 - bounds.width } ?? left
        string.draw(at: CGPoint(x: x.rounded(), y: floor((size.height - bounds.height) / 2)),
                    withAttributes: attributes)
    }

    private func drawMeter(_ style: UsageStyle, value: Int?, in frame: CGRect, context: CGContext) {
        if style == .percentage {
            drawText((value.map(String.init) ?? "–") + "%", endingAt: frame.maxX)
            return
        }
        guard let value else {
            // A missing sample (e.g. after sleep) is different from an idle CPU.
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: frame.midX - 3, y: frame.midY - 1, width: 6, height: 2))
            return
        }
        let fraction = CGFloat(min(100, max(0, value))) / 100
        context.saveGState()
        defer { context.restoreGState() }
        if style == .ring {
            let thickness: CGFloat = 2.5
            context.setLineWidth(thickness)
            context.setStrokeColor(gray: 0, alpha: 0.28)
            context.strokeEllipse(in: frame.insetBy(dx: thickness / 2, dy: thickness / 2))
            guard fraction > 0 else { return }
            context.setStrokeColor(gray: 0, alpha: 1)
            context.addArc(center: CGPoint(x: frame.midX, y: frame.midY),
                           radius: (frame.width - thickness) / 2, startAngle: .pi / 2,
                           endAngle: .pi / 2 - 2 * .pi * fraction, clockwise: true)
            context.strokePath()
        } else {
            let vertical = style == .verticalBar
            let track = vertical ? frame : frame.insetBy(dx: 0, dy: 4)
            context.addPath(CGPath(roundedRect: track, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
            context.clip()
            context.setFillColor(gray: 0, alpha: 0.28)
            context.fill(track)
            var fill = track
            if vertical { fill.size.height *= fraction } else { fill.size.width *= fraction }
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(fill)
        }
    }

    private func drawThermal(_ state: ProcessInfo.ThermalState) {
        func symbol(_ name: String, in rect: CGRect) {
            let config = NSImage.SymbolConfiguration(pointSize: 24, weight: .semibold)
            guard let icon = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                    .withSymbolConfiguration(config) else {
                drawText("?", startingAt: rect.minX)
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
        @unknown default: drawText("?", startingAt: thermalFrame.minX)
        }
    }
}
