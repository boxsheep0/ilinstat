import CoreGraphics

/// Menu bar silhouettes in 16 pt, unflipped coordinates.
enum ShapeMeters {
    static func draw(_ style: UsageStyle, value: Int, in frame: CGRect, context c: CGContext,
                     left: Bool, sweat: Bool, blinking: Bool, accent: CGColor? = nil,
                     ink: CGColor = CGColor(gray: 0, alpha: 1)) {
        let fraction = CGFloat(min(100, max(0, value))) / 100
        c.saveGState()
        defer { c.restoreGState() }
        c.clip(to: frame)
        c.translateBy(x: frame.minX, y: frame.minY)
        c.setFillColor(ink)
        c.setStrokeColor(ink)
        switch style {
        case .catEyes:
            if !left {
                c.translateBy(x: frame.width, y: 0)
                c.scaleBy(x: -1, y: 1)
            }
            if let accent { c.setFillColor(accent) }
            eye(c, fraction, sweat: sweat, blinking: blinking)
        case .moonPhase:
            moon(c, fraction, ink: ink, accent: accent)
        case .appleBite:
            // A bite removes fruit, never the surface beneath the meter.
            c.beginTransparencyLayer(in: CGRect(origin: .zero, size: frame.size), auxiliaryInfo: nil)
            apple(c, fraction, accent: accent)
            c.endTransparencyLayer()
        default: break
        }
    }

    private static func eye(_ c: CGContext, _ f: CGFloat, sweat: Bool, blinking: Bool) {
        if sweat {
            // Keep the drop outside the lid without changing the status item width.
            c.move(to: CGPoint(x: 2.1, y: 7))
            c.addCurve(to: CGPoint(x: 2.1, y: 0.5), control1: CGPoint(x: 0.3, y: 4),
                       control2: CGPoint(x: -1.1, y: 0.5))
            c.addCurve(to: CGPoint(x: 2.1, y: 7), control1: CGPoint(x: 5.3, y: 0.5),
                       control2: CGPoint(x: 3.9, y: 4))
            c.fillPath()
            c.translateBy(x: 3.5, y: 0)
            c.scaleBy(x: 18.5 / 22, y: 1)
        }
        let tilt = 1.5 * (1 - f)
        let outer = CGPoint(x: 1, y: 8 + tilt)
        let inner = CGPoint(x: 21, y: 8 - tilt)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        c.setLineWidth(1.8)
        c.move(to: outer)
        if blinking {
            c.addQuadCurve(to: inner, control: CGPoint(x: 11, y: 1))
            c.strokePath()
            return
        }
        let open = 4 + 5 * f
        c.addCurve(to: inner, control1: CGPoint(x: 6, y: 8 + open + tilt),
                   control2: CGPoint(x: 16, y: 8 + open - tilt))
        c.addCurve(to: outer, control1: CGPoint(x: 16, y: 8 - open - tilt),
                   control2: CGPoint(x: 6, y: 8 - open + tilt))
        c.closePath()
        c.strokePath()

        let rx = 1 + 4.9 * f, ry = 2.5 + 3.65 * f
        c.addEllipse(in: CGRect(x: 11 - rx, y: 8 - ry, width: 2 * rx, height: 2 * ry))
        let shine = 0.22 * rx
        c.addEllipse(in: CGRect(x: 11 - 2 * shine, y: 8 + 0.2 * ry, width: 2 * shine, height: 2 * shine))
        c.fillPath(using: .evenOdd)
    }

    private static func moon(_ c: CGContext, _ f: CGFloat, ink: CGColor, accent: CGColor?) {
        let disc = CGRect(x: 0, y: 0, width: 16, height: 16)
        if f < 1 {
            c.setFillColor(ink.copy(alpha: 0.24) ?? ink)
            c.fillEllipse(in: disc)
        }
        guard f > 0 else { return }
        c.setFillColor(accent ?? ink)
        if f == 1 {
            c.fillEllipse(in: disc)
            return
        }
        // A signed horizontal radius moves the terminator through both halves.
        // At any height the lit span is exactly the requested fraction of the disc.
        c.addArc(center: CGPoint(x: 8, y: 8), radius: 8, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
        let r = 8 * (1 - 2 * f), k: CGFloat = 0.55228475
        c.addCurve(to: CGPoint(x: 8 + r, y: 8), control1: CGPoint(x: 8 + k * r, y: 0),
                   control2: CGPoint(x: 8 + r, y: 8 - k * 8))
        c.addCurve(to: CGPoint(x: 8, y: 16), control1: CGPoint(x: 8 + r, y: 8 + k * 8),
                   control2: CGPoint(x: 8 + k * r, y: 16))
        c.fillPath()
    }

    private static let bites: [(height: CGFloat, radius: CGFloat)] = [(7.5, 3), (4.5, 3), (7, 3.5), (5.7, 3.8)]

    private static func apple(_ c: CGContext, _ f: CGFloat, accent: CGColor?) {
        // Wide, round fruit with a central stalk, a single leaf and two cheeks.
        c.move(to: CGPoint(x: 8.5, y: 11.3))
        c.addCurve(to: CGPoint(x: 0.5, y: 7), control1: CGPoint(x: 4.6, y: 13.2),
                   control2: CGPoint(x: 0.5, y: 11))
        c.addCurve(to: CGPoint(x: 8.5, y: 0.9), control1: CGPoint(x: 0.5, y: 2.9),
                   control2: CGPoint(x: 3.4, y: -1.1))
        c.addCurve(to: CGPoint(x: 16.5, y: 7), control1: CGPoint(x: 13.6, y: -1.1),
                   control2: CGPoint(x: 16.5, y: 2.9))
        c.addCurve(to: CGPoint(x: 8.5, y: 11.3), control1: CGPoint(x: 16.5, y: 11),
                   control2: CGPoint(x: 12.4, y: 13.2))
        c.closePath()
        c.fillPath()
        c.setLineWidth(1.6)
        c.setLineCap(.round)
        c.move(to: CGPoint(x: 8.5, y: 10.7))
        c.addQuadCurve(to: CGPoint(x: 10.8, y: 15), control: CGPoint(x: 8.8, y: 13.6))
        c.strokePath()
        if let accent { c.setFillColor(accent) }
        c.move(to: CGPoint(x: 8, y: 12.5))
        c.addQuadCurve(to: CGPoint(x: 3.2, y: 15.7), control: CGPoint(x: 4.4, y: 12.1))
        c.addQuadCurve(to: CGPoint(x: 8, y: 12.5), control: CGPoint(x: 7.1, y: 16.1))
        c.fillPath()

        // Successive bites alternate sides, leaving a visible stem and core.
        c.setBlendMode(.clear)
        let count = Int((f * CGFloat(2 * bites.count)).rounded())
        for index in 0..<count {
            let row = index / 2
            let x = index.isMultiple(of: 2) ? CGFloat(row) : 17 - CGFloat(row)
            let (y, radius) = bites[row]
            c.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
        }
    }
}
