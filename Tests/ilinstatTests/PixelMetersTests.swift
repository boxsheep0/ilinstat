import CoreGraphics
import Testing
@testable import ilinstat

/// A one-point white frame exposes any spill into adjacent labels.
private func pixelMeter(_ style: UsageStyle, width: Int, value: Int, reacting: Bool = false,
                        accent: CGColor? = nil) throws -> [UInt8] {
    let stride = width + 2
    let context = try #require(CGContext(data: nil, width: stride, height: 18, bitsPerComponent: 8,
        bytesPerRow: stride, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: stride, height: 18))
    PixelMeters.draw(style, value: value, in: CGRect(x: 1, y: 1, width: width, height: 16),
                     context: context, reacting: reacting, accent: accent)
    let data = try #require(context.data).assumingMemoryBound(to: UInt8.self)
    let pixels = Array(UnsafeBufferPointer(start: data, count: stride * 18))
    #expect(pixels.prefix(stride).allSatisfy { $0 == 255 })
    #expect(pixels.suffix(stride).allSatisfy { $0 == 255 })
    #expect((1...16).allSatisfy { pixels[$0 * stride] == 255 && pixels[($0 + 1) * stride - 1] == 255 })
    return pixels
}

@Test func workerTransitionsKeepSixDistinctPosesWithoutAnimation() throws {
    var poses = Set<[UInt8]>()
    for (index, range) in [0...20, 21...40, 41...60, 61...80, 81...95, 96...100].enumerated() {
        #expect(range.allSatisfy { PixelMeters.workerStage($0) == index })
        let still = try pixelMeter(.officeWorker, width: 24, value: range.lowerBound)
        let reaction = try pixelMeter(.officeWorker, width: 24, value: range.upperBound, reacting: true)
        #expect(poses.insert(still).inserted)
        #expect(still != reaction)
    }
}

@Test func overtimeWindowsReflectLoadAndStayPut() throws {
    var previous = Set<Int>()
    for (value, count) in [(0, 0), (1, 1), (25, 4), (50, 8), (75, 12), (99, 15), (100, 16)] {
        let pixels = try pixelMeter(.overtime, width: 16, value: value)
        let lit = Set(pixels.indices.filter { pixels[$0] == 0 })
        #expect(previous.isSubset(of: lit))
        previous = lit
        // Seven permanent black pixels on the roof and 2 × 2 per window.
        #expect(lit.count == 7 + count * 4)
    }
}

@Test func petriDishGrowsBeforeEscapeAndStaysInItsFrame() throws {
    var previous = Set<Int>()
    for value in [0, 2, 25, 50, 75, 90, 91, 96, 100] {
        let pixels = try pixelMeter(.petriDish, width: 18, value: value)
        let occupied = Set(pixels.indices.filter { pixels[$0] == 0 })
        #expect(previous.isSubset(of: occupied))
        if value > 0 { #expect(occupied.count > previous.count) }
        #expect(occupied.contains { $0 % 20 == 18 } == (value > 95))
        previous = occupied
    }
}

@Test func pixelMeterAccentsAffectOnlyPartOfTheArt() throws {
    for (style, width) in [(UsageStyle.officeWorker, 24), (.petriDish, 18), (.overtime, 16)] {
        let mono = try pixelMeter(style, width: width, value: 50)
        let tinted = try pixelMeter(style, width: width, value: 50, accent: CGColor(gray: 0.7, alpha: 1))
        #expect(mono != tinted)
        #expect(zip(mono, tinted).contains { $0 == $1 && $0 < 255 })
    }
}
