import SwiftUI
import UIKit

// MARK: - 色彩（深色优先，浅色自动适配）

extension Color {
    static let brand = Color(red: 0.235, green: 0.890, blue: 0.545)
    static let brand2 = Color(red: 0.169, green: 0.702, blue: 1.0)
    static let warn = Color(red: 1.0, green: 0.690, blue: 0.125)
    static let danger = Color(red: 1.0, green: 0.361, blue: 0.478)
    static let ink = Color(red: 0.016, green: 0.078, blue: 0.047)

    static let appBg = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.043, green: 0.059, blue: 0.078, alpha: 1)
            : UIColor(red: 0.949, green: 0.961, blue: 0.980, alpha: 1)
    })
    static let surface = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.078, green: 0.102, blue: 0.133, alpha: 1)
            : UIColor.white
    })
    static let surface2 = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.110, green: 0.145, blue: 0.188, alpha: 1)
            : UIColor(red: 0.929, green: 0.945, blue: 0.969, alpha: 1)
    })
    static let textPrimary = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.957, green: 0.969, blue: 0.980, alpha: 1)
            : UIColor(red: 0.055, green: 0.078, blue: 0.106, alpha: 1)
    })
    static let textMuted = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.545, green: 0.588, blue: 0.659, alpha: 1)
            : UIColor(red: 0.447, green: 0.494, blue: 0.557, alpha: 1)
    })
    static let hairline = Color.primary.opacity(0.07)
    static let brandGradient = LinearGradient(
        colors: [.brand, .brand2],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - 格式化

enum Fmt {
    static let weekdayNames = ["一", "二", "三", "四", "五", "六", "日"]
    static let weekdayShort = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]

    private static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let monthDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 · EEE"
        return f
    }()

    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f
    }()

    private static let shortDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f
    }()

    static func dayKey(_ date: Date) -> String { dayKeyFormatter.string(from: date) }
    static func monthDay(_ date: Date) -> String { monthDayFormatter.string(from: date) }
    static func monthTitle(_ date: Date) -> String { monthFormatter.string(from: date) }
    static func shortDay(_ date: Date) -> String { shortDayFormatter.string(from: date) }

    static func weekdayShortCN(_ date: Date) -> String {
        let w = Calendar.current.component(.weekday, from: date)
        return weekdayShort[max(0, min(6, w - 1))]
    }

    static func elapsed(_ seconds: TimeInterval) -> String {
        let t = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
    }

    static func durationCN(_ seconds: TimeInterval) -> String {
        let t = max(0, Int(seconds.rounded(.down)))
        if t >= 3600 {
            return "\(t / 3600) 小时 \((t % 3600) / 60) 分"
        }
        return "\(t / 60) 分 \(t % 60) 秒"
    }

    static func minutesShort(_ seconds: TimeInterval) -> String {
        "\(max(0, Int(seconds / 60))) 分钟"
    }

    static func km(_ meters: Double, decimals: Int = 2) -> String {
        String(format: "%.\(decimals)f", meters / 1000)
    }

    static func pace(_ secondsPerKm: Double?) -> String {
        guard let spk = secondsPerKm, spk.isFinite, spk > 0, spk < 3600 else { return "—" }
        let t = Int(spk.rounded())
        return "\(t / 60)'\(String(format: "%02d", t % 60))\""
    }

    static func hm(_ hour: Int, _ minute: Int) -> String {
        String(format: "%02d:%02d", hour, minute)
    }

    static func isoWeekday(_ date: Date) -> Int {
        let w = Calendar.current.component(.weekday, from: date)
        return (w + 5) % 7 + 1
    }

    static func greeting(_ date: Date = Date()) -> String {
        let h = Calendar.current.component(.hour, from: date)
        switch h {
        case 5..<11: return "早上好"
        case 11..<14: return "中午好"
        case 14..<18: return "下午好"
        default: return "晚上好"
        }
    }
}
