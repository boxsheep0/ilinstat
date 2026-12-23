import CoreGraphics

/// Pixel art uses a top-left origin, one point per pixel at the native menu size.
enum PixelMeters {
    static func draw(_ style: UsageStyle, value: Int, in frame: CGRect, context: CGContext,
                     reacting: Bool, accent: CGColor? = nil, ink: CGColor = CGColor(gray: 0, alpha: 1)) {
        let value = min(100, max(0, value))
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: frame)
        context.setShouldAntialias(false)
        context.translateBy(x: frame.minX, y: frame.maxY)
        context.scaleBy(x: 1, y: -1)
        context.setFillColor(ink)
        switch style {
        case .overtime:
            // A rooftop plant room, antenna and a recessed 4 × 4 window grid.
            context.fill(CGRect(x: 3, y: 1, width: 5, height: 1))
            context.fill(CGRect(x: 12, y: 0, width: 1, height: 2))
            context.setFillColor(ink.copy(alpha: 0.17) ?? ink)
            context.fill(CGRect(x: 1, y: 2, width: 14, height: 14))
            context.setFillColor(ink.copy(alpha: 0.68) ?? ink)
            context.fill(CGRect(x: 1, y: 2, width: 1, height: 14))
            context.fill(CGRect(x: 1, y: 15, width: 14, height: 1))
            let lights = count(value)
            context.setFillColor(accent ?? ink)
            for (index, window) in windows.enumerated() {
                if index == lights { context.setFillColor(ink.copy(alpha: 0.17) ?? ink) }
                context.fill(window)
            }
        case .petriDish:
            let cells = count(value)
            context.setFillColor(ink.copy(alpha: 0.55) ?? ink)
            context.fill(rim)
            context.setFillColor(ink)
            for index in 0..<cells {
                if index == cells - 1 { context.setFillColor(accent ?? ink) }
                context.fill(colonies[index])
            }
            // Leave the two rightmost points inside our own frame for escapees.
            if value > 90 {
                context.fill(CGRect(x: 15, y: 4, width: 2, height: 1))
                if value > 95 { context.fill(CGRect(x: 16, y: 1, width: 2, height: 2)) }
            }
        case .officeWorker:
            let worker = workers[workerStage(value)]
            context.fill(reacting ? worker.reaction : worker.idle)
            context.setFillColor(ink.copy(alpha: 0.5) ?? ink)
            context.fill(worker.shade)
            if let accent { context.setFillColor(accent) }
            context.fill(worker.screen)
        default:
            break
        }
    }

    static func workerStage(_ value: Int) -> Int {
        switch value {
        case ...20: 0
        case ...40: 1
        case ...60: 2
        case ...80: 3
        case ...95: 4
        default: 5
        }
    }

    // Reserve empty and full for the endpoints. A steady reading never reshuffles.
    private static func count(_ value: Int) -> Int {
        if value == 0 { return 0 }
        if value == 100 { return 16 }
        return min(15, max(1, (16 * value + 50) / 100))
    }

    private static let order = [5, 14, 3, 8, 10, 0, 7, 13, 2, 9, 15, 4, 11, 1, 12, 6]
    private static let windows = order.map {
        CGRect(x: 3 + ($0 % 4) * 3, y: 3 + ($0 / 4) * 3, width: 2, height: 2)
    }
    private static let rim = [
        CGRect(x: 1, y: 0, width: 14, height: 1),
        CGRect(x: 1, y: 15, width: 14, height: 1),
        CGRect(x: 0, y: 1, width: 1, height: 14),
        CGRect(x: 15, y: 1, width: 1, height: 2),
        CGRect(x: 15, y: 6, width: 1, height: 9)
    ]

    private static let colonies: [[CGRect]] = order.enumerated().map { index, id in
        let x = 2 + (id % 4) * 3
        let y = 2 + (id / 4) * 3
        switch index % 4 {
        case 0:
            return [CGRect(x: x, y: y + 1, width: 3, height: 1),
                    CGRect(x: x + 1, y: y, width: 1, height: 3)]
        case 1:
            return [CGRect(x: x, y: y, width: 1, height: 2),
                    CGRect(x: x + 1, y: y + 1, width: 1, height: 2)]
        case 2:
            return [CGRect(x: x + 1, y: y + 1, width: 2, height: 2)]
        default:
            return [CGRect(x: x + 1, y: y, width: 2, height: 1),
                    CGRect(x: x, y: y + 1, width: 2, height: 1)]
        }
    }

    /// Decode six tiny sprites once. +/- shift the hands, steam or motion lines
    /// on a transition. The seated and table-flip silhouettes stand on their own.
    private struct Worker {
        var idle: [CGRect] = []
        var reaction: [CGRect] = []
        var shade: [CGRect] = []
        var screen: [CGRect] = []

        init(_ sprite: String) {
            for (y, row) in sprite.split(separator: "\n").enumerated() {
                for (x, symbol) in row.enumerated() {
                    let dot = CGRect(x: x, y: y, width: 1, height: 1)
                    switch symbol {
                    case "#":
                        idle.append(dot)
                        reaction.append(dot)
                    case "-": idle.append(dot)
                    case "+": reaction.append(dot)
                    case ":": shade.append(dot)
                    case "@": screen.append(dot)
                    default: break
                    }
                }
            }
        }
    }

    private static let workers = [
        // Sleeping
        Worker("""
        .....++++...-----.......
        ........+......-........
        .......+......-.........
        ......+......-.....#####
        .....++++...-----..#@@@#
        .........#####.....#@@@#
        ::.....####...#....#@@@#
        ::....####..#.#....#####
        ::..######..#.#......#..
        ::.#############....####
        ::.####.################
        ::.#####.#............#.
        ::::::##.#............#.
        ..::...#.#............#.
        ..::...#.#............#.
        :::::..#.#............#.
        """),
        // Coffee
        Worker("""
        ....#####..+.-..........
        ...#######..+.-.........
        ...###...#.+.-..........
        ...##..#.#.........#####
        ...##....#.######..#@@@#
        ....##..#..####.#..#@@@#
        ::...###...######..#@@@#
        ::..###...#####....#####
        ::.#########.........#..
        ::.####.............####
        ::.####.################
        ::.#####.#............#.
        ::::::##.#............#.
        ..::...#.#............#.
        ..::...#.#............#.
        :::::..#.#............#.
        """),
        // Typing
        Worker("""
        ....#####...............
        ...#######..............
        ...###...#..............
        ...##..#.#.........#####
        ...##....#.........#@@@#
        ....##..#..........#@@@#
        ::...###...........#@@@#
        ::..###..+..++.....#####
        ::.##########--......#..
        ::.####....--..--...####
        ::.####.################
        ::.#####.#............#.
        ::::::##.#............#.
        ..::...#.#............#.
        ..::...#.#............#.
        :::::..#.#............#.
        """),
        // Frantic typing
        Worker("""
        ........................
        .......#####............
        .###..#######...........
        ..--..###...#..#...#####
        ......##..#.#...+..#@@@#
        ......##....#..#...#@@@#
        ::.....###.##..-...#@@@#
        ::...######...++...#####
        ::..#####.##++--.....#..
        ::.######..--..--...####
        ::.####.################
        ::.#####.#............#.
        ::::::##.#............#.
        ..::...#.#............#.
        ..::...#.#............#.
        :::::..#.#............#.
        """),
        // Afterimages
        Worker("""
        .+++..........+.#.......
        ..---..#####...-........
        .###..#######.+.+.......
        ..---.###...#..#...#####
        .+++..##..#.#.-.-..#@@@#
        ......##....#..+...#@@@#
        ::.....###.##::::..#@@@#
        ::...######++...+..#####
        ::..######-------....#..
        ::.######..::::::...####
        ::.####.################
        ::.#####.#............#.
        ::::::##.#............#.
        ..::...#.#............#.
        ..::...#.#............#.
        :::::..#.#............#.
        """),
        // Table flip
        Worker("""
        +....--...-.+.####......
        -..+....+.+.-#@@@#......
        .-...........#@@@#......
        ....#####.....###.......
        ...#######..##.#....##..
        ##.##...##..#......###..
        .#.###.###.##.....####..
        .#.##...####.....###.##.
        .##.#.#.#.#.....###...##
        ..#########....###......
        ...#####......###.......
        ....###......###........
        ....###.....#####.......
        ...#####....##..##......
        ..##..##.........##.....
        .##....##.........##....
        """)
    ]
}
