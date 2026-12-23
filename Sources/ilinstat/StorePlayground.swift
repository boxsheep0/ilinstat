#if APP_STORE
import Foundation

/// Adapt whole-Mac samples to the shared games. A row's integer key here is
/// only a lane or sample index. No process IDs or process names are read.
enum StorePlayground {
    static func receipt(_ history: StoreHistory) -> ProcessRanking {
        let cpu = history.cpu.last.map { [ProcessReading(pid: 0, name: "CPU", value: Double($0.percent))] }
        let ram = history.ram.last.map {
            [ProcessReading(pid: 1, name: "RAM · \($0.percent)%", value: Double($0.used))]
        }
        return ProcessRanking(cpu: cpu, ram: ram ?? [])
    }

    // The same rounded integer the menu bar shows. Smaller bands at the
    // quiet end let an otherwise idle Mac have more than one likely result.
    static let bands = [0...4, 5...9, 10...19, 20...49, 50...100]

    static func race(_ history: StoreHistory) -> [ProcessReading]? {
        guard let cpu = history.cpu.last else { return nil }
        let usage = Double(cpu.percent)
        return bands.enumerated().map { index, band in
            ProcessReading(pid: pid_t(index), name: "\(band.lowerBound)–\(band.upperBound)%", value: usage)
        }
    }

    static func matches(_ row: ProcessReading) -> Bool {
        let index = Int(row.pid)
        return bands.indices.contains(index) && bands[index].contains(Int(row.value))
    }

    static func music(_ history: StoreHistory, language: AppLanguage) -> [ProcessReading] {
        let samples = history.ram.suffix(ProcessLimits.choices.last ?? 10)
        var previous: Double?
        return samples.enumerated().map { index, sample in
            let bytes = Double(sample.used)
            let label = previous.map { change(bytes - $0) } ?? language.text("Start", "起點", "起点")
            previous = bytes
            return ProcessReading(pid: pid_t(index), name: label, value: bytes)
        }
    }

    private static func change(_ bytes: Double) -> String {
        guard bytes != 0 else { return "±0 KB" }
        let sign = bytes > 0 ? "+" : "−"
        let amount = abs(bytes)
        if amount < 1024 { return "\(sign)\(Int(amount)) B" }
        if amount < 1_048_576 { return sign + String(format: "%.0f KB", amount / 1024) }
        return sign + DashboardFormat.memory(amount)
    }

    // Small changes disappear in whole percentages. Stretch the window's
    // observed byte range across the scale without reordering the samples.
    static func notes(_ ram: [ProcessReading]) -> [Quintet.Note] {
        let rows = ram.filter { $0.value.isFinite && $0.value >= 0 }.suffix(ProcessLimits.choices.last ?? 10)
        let values = rows.map(\.value)
        guard let low = values.min(), let high = values.max() else { return [] }
        let top = Quintet.scale.count - 1
        return rows.map { row in
            let position = high == low ? 0.5 : (row.value - low) / (high - low)
            return Quintet.Note(process: row, pitch: Int((position * Double(top)).rounded()),
                                sustain: 0.8 + 0.6 * position)
        }
    }
}
#endif
