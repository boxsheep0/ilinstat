import AppKit
import Testing
@testable import ilinstat

@MainActor
@Test func cafeUsesSystemHeatAndLocalizesEveryDish() throws {
    _ = NSApplication.shared
    let menus: [(AppLanguage, String, [String])] = [
        (.english, "蘋記冰室", ["Iced lemon tea", "Silk-stocking milk tea", "Pineapple bun & butter", "Claypot sausage rice"]),
        (.traditional, "蘋記冰室", ["凍檸茶", "絲襪奶茶", "菠蘿油", "臘腸煲仔飯"]),
        (.simplified, "苹记冰室", ["冻柠茶", "丝袜奶茶", "菠萝油", "腊肠煲仔饭"])
    ]
    for (language, shop, dishes) in menus {
        let cafe = CafeView(language: language)
        let receipt = try #require(cafe.subviews.first { $0.identifier?.rawValue == "cafeReceipt" })
        let choices = try #require(cafe.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        #expect(receipt.accessibilityLabel() == shop)
        #expect(choices.selectedSegment == 0)
        #expect(choices.segmentCount == 5)
        #expect(cafe.bounds.contains(choices.frame))
        for (index, state) in ThermalLabels.states.enumerated() {
            cafe.update(thermal: state, ranking: nil)
            let order = try #require(receipt.accessibilityValue() as? String)
            #expect(order.hasPrefix(language.thermalLabel(state)))
            #expect(order.contains(dishes[index]))
            #expect(order.contains("HK$ 0.00"))
            #expect(choices.toolTip(forSegment: 0) == language.thermalLabel(state))
        }
    }
}

@MainActor
@Test func cafePreviewKeepsRankingsLiveAndReturnsToLatestHeat() throws {
    _ = NSApplication.shared
    let cafe = CafeView(language: .traditional)
    let receipt = try #require(cafe.subviews.first { $0.identifier?.rawValue == "cafeReceipt" })
    let choices = try #require(cafe.subviews.compactMap { $0 as? NSSegmentedControl }.first)
    func select(_ segment: Int) {
        choices.selectedSegment = segment
        _ = choices.sendAction(choices.action, to: choices.target)
    }
    let longName = String(repeating: "Helper", count: 20)
    let cpu = ProcessReading(pid: 1, name: longName, value: 12.3)
    let ram = ProcessReading(pid: 2, name: "Xcode", value: 3 * 1_073_741_824)
    cafe.update(thermal: .nominal, ranking: ProcessRanking(cpu: nil, ram: [ram]))
    select(4)
    cafe.update(thermal: .fair, ranking: ProcessRanking(cpu: [cpu], ram: [ram]))
    let preview = try #require(receipt.accessibilityValue() as? String)
    #expect(preview.hasPrefix("預覽 · 過熱"))
    #expect(preview.contains("臘腸煲仔飯"))
    #expect(preview.contains("主廚 \(longName) 12.3% CPU"))
    #expect(preview.contains("霸位 Xcode 3.0 GB"))
    #expect(choices.toolTip(forSegment: 0) == "微熱")
    select(0)
    let live = try #require(receipt.accessibilityValue() as? String)
    #expect(live.hasPrefix("微熱"))
    #expect(live.contains("絲襪奶茶"))
    #expect(live.contains("已計入電費單"))
    cafe.update(thermal: .fair, ranking: ProcessRanking(cpu: [], ram: []))
    let empty = try #require(receipt.accessibilityValue() as? String)
    #expect(!empty.contains(longName))
    #expect(!empty.contains("Xcode"))
    #expect(!empty.contains("12.3%"))
}
