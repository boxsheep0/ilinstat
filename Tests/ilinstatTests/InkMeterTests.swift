import AppKit
import Testing
@testable import ilinstat

@MainActor
@Test func inkMeterThickensInPlaceAcrossSystemAndCustomFamilies() throws {
    _ = NSApplication.shared
    for family in [nil] + FontCatalog.favorites.map(Optional.some) {
        let font = ReadingFonts(.init(latin: family)).menuLatin
        if let family, font.familyName != family { continue }
        for label in ["CPU", "RAM"] {
            let meter = InkMeter(label: label, font: font)
            for scale in [1, 2] {
                let width = Int(meter.width) * scale
                let height = 16 * scale
                let context = try #require(CGContext(data: nil, width: width, height: height,
                    bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
                let frame = CGRect(x: 0, y: 0, width: meter.width, height: 16)
                context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
                var previous = 0
                for value in [0, 10, 25, 50, 75, 90, 100] {
                    context.clear(frame)
                    meter.draw(value: value, in: frame, context: context, ink: CGColor(gray: 1, alpha: 1))
                    var coverage = 0
                    var columns = Set<Int>()
                    var light = 0
                    for pixel in 0..<(width * height) {
                        let alpha = bytes[4 * pixel + 3]
                        coverage += Int(alpha)
                        light += Int(bytes[4 * pixel])
                        if alpha > 0 { columns.insert(pixel % width) }
                    }
                    #expect(coverage > previous, "\(font.fontName) \(label) \(value)% at \(scale)x")
                    #expect(light > coverage / 2)
                    if scale == 2 {
                        let runs = columns.filter { !columns.contains($0 - 1) }
                        #expect(runs.count >= 3, "\(font.fontName) \(label) at \(value)%")
                    }
                    previous = coverage
                }
            }
        }
    }
}
