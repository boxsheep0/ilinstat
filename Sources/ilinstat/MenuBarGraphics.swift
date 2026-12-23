import AppKit

/// Keep thermal text in the native button title so template tinting doesn't erase emoji colors.
struct MenuBarGraphics {
    private let font: NSFont
    private let compact: Bool
    private let cpuStyle: UsageStyle
    private let ramStyle: UsageStyle
    let thermalIcon: Bool
    private static let iconWidth: CGFloat = 19
    private static let height: CGFloat = 18
    private let labelsWidth: CGFloat
    var nativeGap: CGFloat

    init?(preferences: Preferences, font: NSFont) {
        guard preferences.cpuStyle != .percentage || preferences.ramStyle != .percentage
                || preferences.thermalIcon else { return nil }
        self.font = font
        compact = preferences.compactMenuBar
        cpuStyle = preferences.cpuStyle
        ramStyle = preferences.ramStyle
        thermalIcon = preferences.thermalIcon
        // AppKit normally inserts 2 pt before a native title. Check the live cell
        // after configuration so other system metrics also get the requested gap.
        nativeGap = thermalIcon ? 0 : 2

        labelsWidth = compact ? 0 : ["CPU", "RAM"].reduce(CGFloat.zero) {
            $0 + ceil(($1 as NSString).size(withAttributes: [.font: font]).width) + MenuBarFormat.labelGap
        }
    }

    private func meterWidth(_ style: UsageStyle, value: Int?) -> CGFloat {
        switch style {
        case .percentage:
            let text = MenuBarFormat.percent(value) as NSString
            return ceil(text.size(withAttributes: [.font: font]).width)
        case _ where value == nil: return 6 // Missing sample draws just a dash.
        case .ring: return 16
        case .verticalBar: return 8
        case .horizontalBar: return 28
        }
    }

    func image(cpu: Int?, ram: Int?, thermal: ProcessInfo.ThermalState) -> NSImage {
        let cpuWidth = meterWidth(cpuStyle, value: cpu)
        let ramWidth = meterWidth(ramStyle, value: ram)
        let width = labelsWidth + cpuWidth + ramWidth
            + 2 * MenuBarFormat.itemGap + (thermalIcon ? Self.iconWidth : 0)
        let size = NSSize(width: width - nativeGap, height: Self.height)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            var right = width
            if thermalIcon {
                right -= Self.iconWidth
                ThermalGlyph.draw(thermal, in: CGRect(x: right, y: 0, width: Self.iconWidth, height: Self.height))
            }
            for (label, style, value, length) in [("RAM", ramStyle, ram, ramWidth), ("CPU", cpuStyle, cpu, cpuWidth)] {
                right -= MenuBarFormat.itemGap
                if style == .percentage {
                    right = drawText(MenuBarFormat.percent(value), endingAt: right)
                } else {
                    right -= length
                    let frame = CGRect(x: right, y: 1, width: length, height: 16)
                    drawMeter(style, value: value, in: frame, context: context)
                }
                if !compact {
                    right = drawText(label, endingAt: right - MenuBarFormat.labelGap)
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private func drawText(_ text: String, endingAt right: CGFloat) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let string = text as NSString
        let bounds = string.size(withAttributes: attributes)
        let x = right - ceil(bounds.width)
        string.draw(at: CGPoint(x: x, y: floor((Self.height - bounds.height) / 2)), withAttributes: attributes)
        return x
    }

    private func drawMeter(_ style: UsageStyle, value: Int?, in frame: CGRect, context: CGContext) {
        guard let value else {
            // A missing sample (e.g. after sleep) is different from an idle CPU.
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: frame.minX, y: frame.midY - 1, width: frame.width, height: 2))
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
