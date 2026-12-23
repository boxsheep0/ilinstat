import CoreGraphics
import Testing
@testable import ilinstat

/// Alpha in points, with the same bottom-left origin as the menu image.
private struct Silhouette {
    let width: Int
    let scale: Int
    let alpha: [UInt8]

    init(_ style: UsageStyle, _ value: Int, scale: Int = 2, left: Bool = true,
         sweat: Bool = false, blinking: Bool = false, opaqueBackground: Bool = false) throws {
        self.scale = scale
        width = (style == .catEyes ? 22 : style == .appleBite ? 17 : 16) * scale
        let height = 16 * scale
        let c = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 2, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        c.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        let frame = CGRect(x: 0, y: 0, width: width / scale, height: 16)
        if opaqueBackground {
            c.setFillColor(gray: 1, alpha: 1)
            c.fill(frame)
        }
        ShapeMeters.draw(style, value: value, in: frame, context: c, left: left, sweat: sweat, blinking: blinking)
        let data = try #require(c.data).assumingMemoryBound(to: UInt8.self)
        let count = width * height
        alpha = withExtendedLifetime(c) {
            (0..<count).map { data[2 * $0 + 1] }
        }
    }

    var coverage: Double { alpha.reduce(0.0) { $0 + Double($1) } }

    subscript(x: Int, y: Int) -> UInt8 {
        alpha[((16 - y) * scale - 1) * width + x * scale]
    }
}

@Test(arguments: [1, 2])
func catPupilsOpenBlinkAndSweatOnTheOuterEdge(scale: Int) throws {
    let readings = try [0, 25, 50, 75, 100].map { try Silhouette(.catEyes, $0, scale: scale) }
    let amounts = readings.map(\.coverage)
    #expect(zip(amounts, amounts.dropFirst()).allSatisfy { $0 < $1 })
    #expect(readings[0][7, 8] == 0)
    #expect(readings[4][7, 8] > 200)

    let closed = try Silhouette(.catEyes, 100, scale: scale, blinking: true)
    #expect(closed.coverage > 0 && closed.coverage < amounts[0])
    let left = try Silhouette(.catEyes, 100, scale: scale, sweat: true)
    let right = try Silhouette(.catEyes, 100, scale: scale, left: false, sweat: true)
    #expect(left[2, 2] > 200 && left[19, 2] == 0)
    #expect(right[2, 2] == 0 && right[19, 2] > 200)
}

@Test(arguments: [1, 2])
func moonIlluminationFollowsUsageByArea(scale: Int) throws {
    let newMoon = try Silhouette(.moonPhase, 0, scale: scale).coverage
    let fullMoon = try Silhouette(.moonPhase, 100, scale: scale).coverage
    #expect(newMoon > 0 && fullMoon > newMoon)
    for percent in [10, 25, 50, 75, 90] {
        let phase = try Silhouette(.moonPhase, percent, scale: scale)
        let lit = (phase.coverage - newMoon) / (fullMoon - newMoon)
        #expect(abs(lit - Double(percent) / 100) < 0.03)
    }
}

@Test(arguments: [1, 2])
func appleGetsSmallerWithEachBiteButKeepsItsCore(scale: Int) throws {
    let fruit = try [0, 12, 25, 37, 50, 62, 75, 87, 100].map { try Silhouette(.appleBite, $0, scale: scale) }
    let amounts = fruit.map(\.coverage)
    #expect(zip(amounts, amounts.dropFirst()).allSatisfy { $0 > $1 })
    #expect(fruit[0][3, 6] > 200 && fruit[0][13, 6] > 200)
    #expect(fruit[8][3, 6] == 0 && fruit[8][13, 6] == 0)
    #expect(fruit[8][8, 6] > 200)
    let composite = try Silhouette(.appleBite, 100, scale: scale, opaqueBackground: true)
    #expect(composite.alpha.allSatisfy { $0 == 255 })
}
