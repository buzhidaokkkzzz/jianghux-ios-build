import Foundation

/// 全局配置：号位数量由每个 target 的 Info.plist (SLOT_COUNT) 注入
enum SlotConfig {
    /// 启动网页锁死，不允许修改
    static let lockedURL = URL(string: "http://175.178.190.184/")!

    static let slotCount: Int = {
        let raw = Bundle.main.object(forInfoDictionaryKey: "SLOT_COUNT")
        if let n = raw as? Int { return min(max(n, 1), 6) }
        if let s = raw as? String, let n = Int(s) { return min(max(n, 1), 6) }
        return 1
    }()

    private static let cn = ["一", "二", "三", "四", "五", "六"]

    static func slotName(_ slot: Int) -> String {
        "\(cn[index(slot)])号位"
    }

    static func slotShortName(_ slot: Int) -> String {
        "\(cn[index(slot)])号"
    }

    /// 号位数量的中文（副标题文案，如"双开运行"）
    static var countWord: String {
        ["", "单", "双", "三", "四", "五", "六"][min(max(slotCount, 1), 6)]
    }

    private static func index(_ slot: Int) -> Int {
        min(max(slot, 1), 6) - 1
    }
}
