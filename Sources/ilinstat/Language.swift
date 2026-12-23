import Foundation

enum AppLanguage: String, CaseIterable, Sendable {
    case system, english, traditional, simplified

    func resolved(preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard self == .system else { return self }
        for identifier in preferred {
            let parts = Locale.Language.Components(identifier: identifier)
            switch parts.languageCode?.identifier {
            case "en": return .english
            case "zh":
                // A user's explicit writing system takes precedence over their region.
                switch parts.script?.identifier {
                case "Hant": return .traditional
                case "Hans": return .simplified
                default:
                    switch parts.region?.identifier {
                    case "TW", "HK", "MO": return .traditional
                    default: return .simplified
                    }
                }
            default: continue
            }
        }
        return .english
    }

    func text<T>(_ english: T, _ traditional: T, _ simplified: T? = nil) -> T {
        switch self {
        case .system: resolved().text(english, traditional, simplified)
        case .english: english
        case .traditional: traditional
        case .simplified: simplified ?? traditional
        }
    }

    var cpuLabels: [String] {
        [text("User", "使用者", "用户"), text("System", "系統", "系统"), text("Idle", "閒置", "空闲")]
    }

    var ramLabels: [String] {
        [text("App", "App", "应用"), text("Wired", "鎖定", "锁定"), text("Compressed", "壓縮", "压缩")]
    }

    func thermalLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: text("Normal", "正常", "正常")
        case .fair: text("Warm", "微熱", "微热")
        case .serious: text("Hot", "高熱", "高热")
        case .critical: text("Critical", "過熱", "过热")
        @unknown default: text("Unknown", "未知", "未知")
        }
    }

    var login: String { text("Open at Login", "登入時開啟", "登录时打开") }
    var quit: String { text("Quit ilinstat", "結束 ilinstat", "退出 ilinstat") }
    var settings: String { text("Settings", "設定", "设置") }
    var language: String { text("Language", "語言", "语言") }
    var latinFont: String { text("Latin font", "西文字體", "西文字体") }
    var cjkFont: String { text("CJK font", "中日韓字體", "中日韩字体") }
    var menuBar: String { text("Menu bar", "選單列", "菜单栏") }
    var thermal: String { text("Thermal state", "熱況", "发热状态") }
    var thermalText: String { text("Text", "文字", "文字") }
    var thermalIcon: String { text("Icon", "圖示", "图标") }
    var personality: String { text("Personality", "性格", "性格") }
    var customLength: String { text("Up to 10 characters", "最多 10 個字", "最多 10 个字") }
    var compactMenuBar: String { text("Compact menu bar", "精簡選單列", "精简菜单栏") }
    var meterAccents: String { text("Color accents", "點綴色", "点缀色") }
    var followSystem: String { text("System Default", "跟隨系統", "跟随系统") }
    var intervals: String { text("Update intervals", "更新間隔", "更新间隔") }
    var processes: String { text("Top processes", "程序排行", "进程排行") }
    var cpuRanking: String { text("CPU ranking", "CPU 排行") }
    var ramRanking: String { text("RAM ranking", "RAM 排行") }

    func topProcesses(_ count: Int) -> String {
        text("Top \(count)", "前 \(count) 名")
    }

    var done: String { text("Done", "完成", "完成") }
    var options: String { text("Options", "選項", "选项") }
    var activityMonitor: String { text("Activity Monitor", "活動監視器", "活动监视器") }
    var playground: String { text("Playground", "遊樂場", "游乐场") }
    var dashboard: String { text("Dashboard", "儀表板", "仪表盘") }
    var sampling: String { text("Sampling…", "取樣中…", "采样中…") }
    var noProcesses: String { text("No process data", "暫無程序資料", "暂无进程数据") }
    var readableOnly: String {
        text("Only accessible processes are listed", "只列出可讀取的程序", "仅列出可读取的进程")
    }

    func seconds(_ value: Int) -> String {
        text(value == 1 ? "1 second" : "\(value) seconds", "\(value) 秒", "\(value) 秒")
    }

    func usageStyle(_ style: UsageStyle) -> String {
        switch style {
        case .percentage: text("Percentage", "百分比", "百分比")
        case .ring: text("Ring", "圓環", "圆环")
        case .verticalBar: text("Vertical bar", "直條", "竖条")
        case .horizontalBar: text("Horizontal bar", "橫條", "横条")
        case .catEyes: text("Cat Eyes", "貓瞳孔", "猫瞳孔")
        case .overtime: text("Overtime", "加班大廈", "加班大厦")
        case .ink: text("Ink", "活字印刷", "活字印刷")
        case .moonPhase: text("Moon Phase", "月相", "月相")
        case .petriDish: text("Petri Dish", "細菌培養皿", "细菌培养皿")
        case .appleBite: text("Apple Bite", "咬蘋果", "咬苹果")
        case .officeWorker: text("Office Worker", "打工仔", "打工仔")
        }
    }

    func name(of choice: AppLanguage) -> String {
        switch choice {
        case .system: followSystem
        case .english: "English"
        case .traditional: "繁體中文"
        case .simplified: "简体中文"
        }
    }
}
