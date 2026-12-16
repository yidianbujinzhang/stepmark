import Foundation

/// 版本号从 Bundle 实时读取，不在界面里写死。
/// 三段式：大更改第一位 / 中更改第二位 / 小更改第三位（由 scripts/bump_version.py 维护）。
enum AppVersion {
    static var short: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.0"
    }

    static var build: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "0"
    }

    static var display: String {
        "v\(short)"
    }
}
