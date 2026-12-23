import Foundation

/// One immutable score, shared by the paper roll, process list and audio.
struct Quintet: Sendable {
    struct Note: Sendable {
        let process: ProcessReading
        let pitch: Int
        let sustain: Double

        var name: String { scale[pitch].name }
        var frequency: Double { Quintet.frequency(scale[pitch].midi) }
    }

    enum Role: Sendable { case melody, harmony, bass }

    struct Event: Equatable, Sendable {
        let start: Double
        let duration: Double
        let noteIndex: Int
        let midi: Int
        let role: Role
        fileprivate let gain: Double
    }

    static let scale: [(name: String, midi: Int)] = [
        ("G4", 67), ("A4", 69), ("C5", 72), ("D5", 74), ("E5", 76),
        ("G5", 79), ("A5", 81), ("C6", 84), ("D6", 86), ("E6", 88)
    ]
    static let sampleRate = 24_000
    private static func frequency(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }
    static let interval = 0.38
    private static let reflection = 0.081
    let notes: [Note]
    let events: [Event]
    let duration: Double

    init(ram: [ProcessReading]) {
        #if APP_STORE
        notes = StorePlayground.notes(ram)
        #else
        notes = ram.filter { $0.value.isFinite && $0.value > 0 }
            .sorted { $0.value == $1.value ? $0.pid < $1.pid : $0.value > $1.value }
            .prefix(ProcessLimits.choices.last ?? 10).map { process in
                // Swift's hashValue is seeded differently on every launch.
                let name = process.name.precomposedStringWithCanonicalMapping
                let key = name.unicodeScalars.reduce(UInt32(5381)) { ($0 &* 33) &+ $1.value }
                let mb = process.value / 1_048_576
                return Note(process: process, pitch: Int(key) % Self.scale.count,
                            sustain: 0.80 + 0.6 * mb / (mb + 512))
            }
        #endif
        events = Self.arrange(notes)
        duration = events.map { $0.start + $0.duration + Self.reflection }.max() ?? 0
    }

    /// The answer retraces the RAM ranking. Leave a beat between phrases and
    /// let the last voice ring out over a rolled C chord.
    private static func arrange(_ notes: [Note]) -> [Event] {
        // C, Am, F, Gsus4. The bass changes every two beats, the inner
        // voices alternate on the offbeats. Keep them below the melody.
        let chords: [(bass: Int, low: Int, high: Int)] = [
            (48, 55, 64), (45, 52, 60), (41, 57, 60), (43, 50, 60)
        ]
        var result: [Event] = []
        for answer in [false, true] {
            for beat in notes.indices {
                let index = answer ? notes.count - beat - 1 : beat
                let note = notes[index]
                let start = Double((answer ? notes.count + 1 : 0) + beat) * interval
                let last = beat == notes.count - 1
                let strong = beat.isMultiple(of: 2)
                func strike(_ role: Role, _ midi: Int, after: Double, length: Double, gain: Double) {
                    result.append(Event(start: start + after, duration: length, noteIndex: index,
                                        midi: midi, role: role, gain: gain))
                }

                strike(.melody, scale[note.pitch].midi, after: 0,
                       length: note.sustain + (answer && last ? 0.6 : 0), gain: strong ? 0.18 : 0.15)
                if last {
                    let chord = answer ? chords[0] : chords[3]
                    strike(.bass, chord.bass, after: 0, length: answer ? 1.8 : 1.0, gain: 0.10)
                    strike(.harmony, chord.low, after: 0.10, length: answer ? 1.5 : 0.9, gain: 0.08)
                    strike(.harmony, answer ? chord.high : 55, after: 0.23, length: answer ? 1.6 : 0.8, gain: 0.07)
                } else {
                    let chord = chords[(beat / 2 + (answer ? 1 : 0)) % chords.count]
                    if strong { strike(.bass, chord.bass, after: 0, length: 1.25, gain: 0.095) }
                    strike(.harmony, strong ? chord.low : chord.high, after: interval * 0.52, length: 0.88, gain: 0.075)
                }
            }
        }
        return result
    }

    /// A damped sine. The recurrence needs trigonometry only at the strike.
    private struct Partial {
        private let coefficient, damping: Double
        private var current = 0.0
        private var next: Double

        init(_ frequency: Double, gain: Double, decay: Double) {
            let rate = Double(sampleRate)
            let angle = 2 * Double.pi * frequency / rate
            let radius = exp(-1 / (rate * decay))
            coefficient = 2 * radius * cos(angle)
            damping = radius * radius
            next = gain * radius * sin(angle)
        }

        mutating func sample() -> Double {
            let value = current
            (current, next) = (next, coefficient * next - damping * current)
            return value
        }
    }

    func pcm() -> [Int16] {
        guard !events.isEmpty else { return [] }
        let rate = Double(Self.sampleRate)
        var mix = [Double](repeating: 0, count: Int((duration * rate).rounded()))
        for event in events {
            let start = Int((event.start * rate).rounded())
            let end = Int(((event.start + event.duration) * rate).rounded())
            let hz = Self.frequency(event.midi)
            // Softer high tines, a slightly mistuned octave and a short,
            // inharmonic glint. Bass uses a warmer third harmonic instead.
            let gain = event.gain * min(1, pow(440 / hz, 0.28))
            let bass = event.role == .bass
            var tine = Partial(hz, gain: gain, decay: event.duration / 4.2)
            var body = Partial(hz * 2.003, gain: gain * (bass ? 0.55 : 0.30), decay: event.duration / 7)
            var strike = Partial(hz * (bass ? 3 : 5.39), gain: gain * (bass ? 0.22 : 0.12), decay: 0.043)
            for frame in start..<end {
                let attack = Double(frame - start) / (rate * 0.003)
                let release = Double(end - 1 - frame) / (rate * 0.035)
                mix[frame] += (tine.sample() + body.sample() + strike.sample()) * min(1, attack, release)
            }
        }
        // Two quiet room reflections. Work backwards to avoid feeding the
        // reflections back into themselves or allocating another buffer.
        let early = Int(0.037 * rate)
        let late = Int(Self.reflection * rate)
        for frame in (0..<(mix.count - late)).reversed() {
            let dry = mix[frame]
            mix[frame + early] += 0.13 * dry
            mix[frame + late] += 0.08 * dry
        }
        let peak = mix.reduce(0.0) { max($0, abs($1)) }
        let scale = Double(Int16.max) * min(1, 0.45 / peak)
        return mix.map { Int16($0 * scale) }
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
