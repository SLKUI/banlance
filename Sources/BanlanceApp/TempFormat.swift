import Foundation
import BanlanceKit

/// 温度单位：跟随系统（按区域判断）/ 摄氏 / 华氏
enum TempUnitOption: String, CaseIterable, Identifiable {
    case system, celsius, fahrenheit
    var id: String { rawValue }

    func title(en: Bool) -> String {
        switch self {
        case .system: return en ? "System" : "跟随系统"
        case .celsius: return en ? "Celsius" : "摄氏"
        case .fahrenheit: return en ? "Fahrenheit" : "华氏"
        }
    }
}

/// 全局温度格式化（只做显示换算，内部一律存摄氏度）
enum TempFmt {
    /// 当前生效的单位（由 AppModel 在启动与设置变更时写入）
    nonisolated(unsafe) static var resolved: TempUnitOption = .celsius

    static func resolve(_ setting: String) -> TempUnitOption {
        switch setting {
        case "celsius": return .celsius
        case "fahrenheit": return .fahrenheit
        default:
            return Locale.current.measurementSystem == .us ? .fahrenheit : .celsius
        }
    }

    static var isFahrenheit: Bool { resolved == .fahrenheit }
    static var suffix: String { isFahrenheit ? "°F" : "°C" }

    static func value(_ celsius: Double) -> Double {
        isFahrenheit ? celsius * 9 / 5 + 32 : celsius
    }

    /// 只输出数字（不带单位），给 AnimatedNumber / 图表轴用
    static func number(_ celsius: Double, _ decimals: Int = 1) -> String {
        String(format: "%.\(max(0, decimals))f", value(celsius))
    }

    /// 数字 + 单位，例如 "51.4°C" / "124.5°F"
    static func text(_ celsius: Double, _ decimals: Int = 1) -> String {
        number(celsius, decimals) + suffix
    }

    /// 摄氏/华氏之外的绝对阈值文字（例如 40 → "40°C"），随单位换算
    static func threshold(_ celsius: Int) -> String {
        isFahrenheit ? "\(Int((Double(celsius) * 9 / 5 + 32).rounded()))°F" : "\(celsius)°C"
    }
}
