import Foundation

/// One immutable score, shared by the paper roll, process list and audio.
struct Quintet: Sendable {
    struct Note: Sendable {
        let process: ProcessReading
        let pitch: Int
        let sustain: Double

        var name: String { scale[pitch].name }
        var frequency: Double { 440 * pow(2, Double(scale[pitch].midi - 69) / 12) }
    }

    static let scale: [(name: String, midi: Int)] = [
        ("G4", 67), ("A4", 69), ("C5", 72), ("D5", 74), ("E5", 76),
        ("G5", 79), ("A5", 81), ("C6", 84), ("D6", 86), ("E6", 88)
    ]
    static let sampleRate = 24_000
    static let interval = 0.31
    let notes: [Note]

    init(ram: [ProcessReading]) {
        notes = ram.filter { $0.value.isFinite && $0.value > 0 }
            .sorted { $0.value == $1.value ? $0.pid < $1.pid : $0.value > $1.value }
            .prefix(5).map { process in
                // Swift's hashValue is seeded differently on every launch.
                let name = process.name.precomposedStringWithCanonicalMapping
                let key = name.unicodeScalars.reduce(UInt32(5381)) { ($0 &* 33) &+ $1.value }
                let mb = process.value / 1_048_576
                return Note(process: process, pitch: Int(key) % Self.scale.count,
                            sustain: 0.4 + 0.44 * mb / (mb + 512))
            }
    }

    func pcm() -> [Int16] {
        let rate = Double(Self.sampleRate)
        let step = Int(Self.interval * rate)
        var mix: [Double] = []
        for (i, note) in notes.enumerated() {
            let start = i * step
            let count = Int(note.sustain * rate)
            let angularStep = 2 * Double.pi * note.frequency / rate
            mix.append(contentsOf: repeatElement(0, count: max(0, start + count - mix.count)))
            for frame in 0..<count {
                let phase = Double(frame) * angularStep
                let ring = exp(-3.8 * Double(frame) / Double(count))
                let attack = min(1, Double(frame) / (rate * 0.002))
                let release = min(1, Double(count - 1 - frame) / (rate * 0.018))
                // A plucked tine has a bell-like strike that dies away before the fundamental.
                let chime = 0.21 * sin(phase) + 0.055 * sin(phase * 2.003) * ring
                    + 0.035 * sin(phase * 5.39) * ring * ring
                mix[start + frame] += chime * ring * attack * release
            }
        }
        return mix.map { Int16(max(-1, min(1, $0)) * Double(Int16.max)) }
    }

    /// A short, uncompressed, mono WAV for AVAudioPlayer. No files or audio input.
    func wav() -> Data {
        let samples = pcm()
        let byteCount = UInt32(samples.count * 2)
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        put(36 + byteCount)
        data.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16))
        put(UInt16(1)) // PCM
        put(UInt16(1)) // mono
        put(UInt32(Self.sampleRate))
        put(UInt32(Self.sampleRate * 2))
        put(UInt16(2))
        put(UInt16(16))
        data.append(contentsOf: "data".utf8)
        put(byteCount)
        // Both supported macOS architectures use little-endian Int16.
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}
