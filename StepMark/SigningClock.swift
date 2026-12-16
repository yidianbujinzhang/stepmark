import Foundation
import SwiftUI
import UserNotifications

// MARK: - 到期等级

enum SigningLevel {
    case safe
    case soon
    case urgent
    case expired

    var label: String {
        switch self {
        case .safe: return "正常"
        case .soon: return "该重签了"
        case .urgent: return "快过期"
        case .expired: return "已过期"
        }
    }

    var color: Color {
        switch self {
        case .safe: return .brand
        case .soon: return .warn
        case .urgent, .expired: return .danger
        }
    }
}

// MARK: - 状态快照

struct SigningStatus {
    let anchor: Date
    let now: Date

    init(anchor: Date = SigningClock.shared.anchor, now: Date = Date()) {
        self.anchor = anchor
        self.now = now
    }

    var expiry: Date { anchor.addingTimeInterval(SigningClock.period) }
    var remaining: TimeInterval { expiry.timeIntervalSince(now) }
    var isExpired: Bool { remaining <= 0 }

    /// 已经用掉的比例，用来画进度条
    var elapsedFraction: Double {
        guard SigningClock.period > 0 else { return 0 }
        let used = now.timeIntervalSince(anchor) / SigningClock.period
        return min(1, max(0, used))
    }

    var days: Int { max(0, Int(remaining) / 86_400) }
    var hours: Int { max(0, (Int(remaining) % 86_400) / 3_600) }
    var minutes: Int { max(0, (Int(remaining) % 3_600) / 60) }

    var remainingText: String {
        guard remaining > 0 else { return "已过期" }
        if days > 0 { return "\(days) 天 \(hours) 小时" }
        if hours > 0 { return "\(hours) 小时 \(minutes) 分" }
        return "\(max(1, minutes)) 分钟"
    }

    var level: SigningLevel {
        if isExpired { return .expired }
        if remaining <= 86_400 { return .urgent }
        if remaining <= 172_800 { return .soon }
        return .safe
    }

    var expiryText: String {
        SigningStatus.formatter.string(from: expiry)
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()
}

// MARK: - 计时器

/// 免费签名 7 天到期倒计时。
/// 起点优先取安装目录的创建时间：Sideloadly 覆盖重签会重建 bundle，时间自动刷新；
/// 读不到或不合理时退回本地记录 / 当前时间。
final class SigningClock: ObservableObject {
    static let shared = SigningClock()
    static let period: TimeInterval = 7 * 86_400
    /// 到期前 1 天提醒
    static let reminderLead: TimeInterval = 86_400

    @Published private(set) var anchor: Date

    private enum Keys {
        static let anchor = "stepmark.sign.anchor"
        static let notifyID = "stepmark.sign.expiry"
        static let earlyFiredAnchor = "stepmark.sign.earlyFiredAnchor"
    }

    private init() {
        anchor = Self.resolveAnchor()
    }

    private static func resolveAnchor() -> Date {
        let defaults = UserDefaults.standard
        let stored = defaults.object(forKey: Keys.anchor) as? Date

        // 打出来的 ipa 可能提前几小时生成，超过一个周期的创建时间不可信
        let bundle = bundleCreatedAt().flatMap { date -> Date? in
            date.timeIntervalSinceNow > -period ? date : nil
        }

        if let bundle {
            if let stored, stored.timeIntervalSince(bundle) > -60 {
                return stored
            }
            defaults.set(bundle, forKey: Keys.anchor)
            return bundle
        }
        if let stored {
            return stored
        }
        let now = Date()
        defaults.set(now, forKey: Keys.anchor)
        return now
    }

    private static func bundleCreatedAt() -> Date? {
        let path = Bundle.main.bundlePath
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else {
            return nil
        }
        return attributes[.creationDate] as? Date
    }

    /// 用户点「已重新签名」时手动归零
    func reset(enabled: Bool) {
        let now = Date()
        anchor = now
        UserDefaults.standard.set(now, forKey: Keys.anchor)
        UserDefaults.standard.removeObject(forKey: Keys.earlyFiredAnchor)
        Self.scheduleReminder(anchor: now, enabled: enabled)
    }

    // MARK: 到期前提醒

    /// 只在已经授权通知时挂一条，不主动弹权限框
    static func syncReminder(enabled: Bool) {
        scheduleReminder(anchor: shared.anchor, enabled: enabled)
    }

    static func clearReminder() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [Keys.notifyID])
    }

    private static func scheduleReminder(anchor: Date, enabled: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Keys.notifyID])
        guard enabled else { return }

        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
                    || settings.authorizationStatus == .ephemeral else { return }

            let expiry = anchor.addingTimeInterval(period)
            let fireDate = expiry.addingTimeInterval(-reminderLead)
            let now = Date()

            let content = UNMutableNotificationContent()
            content.title = "步迹签名明天到期"
            content.body = "记得用同一个 ipa 重新签名安装，数据不会丢。"
            content.sound = .default

            let trigger: UNNotificationTrigger
            if fireDate > now.addingTimeInterval(60) {
                trigger = UNTimeIntervalNotificationTrigger(
                    timeInterval: fireDate.timeIntervalSince(now),
                    repeats: false
                )
            } else if expiry > now {
                // 已进入到期前 24 小时但还没过期：每个安装周期只立即提醒一次
                let fired = UserDefaults.standard.double(forKey: Keys.earlyFiredAnchor)
                if abs(fired - anchor.timeIntervalSince1970) < 1 { return }
                UserDefaults.standard.set(anchor.timeIntervalSince1970, forKey: Keys.earlyFiredAnchor)
                trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
            } else {
                return
            }

            center.add(UNNotificationRequest(identifier: Keys.notifyID, content: content, trigger: trigger))
        }
    }
}

// MARK: - 「我的」页签名有效期卡片

struct SigningStatusCard: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var clock = SigningClock.shared

    @State private var showResetConfirm = false
    @State private var showHelp = false

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 30)) { context in
            let status = SigningStatus(anchor: clock.anchor, now: context.date)
            Card(padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("签名有效期")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.textMuted)
                        Spacer()
                        Pill(text: status.level.label, tint: status.level.color)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(status.remainingText)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.textPrimary)
                            .monospacedDigit()
                        Text("剩余")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                        Spacer()
                        Text("7 天周期")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.10))
                            Capsule()
                                .fill(status.level.color)
                                .frame(width: max(6, geo.size.width * CGFloat(status.elapsedFraction)))
                        }
                    }
                    .frame(height: 8)

                    HStack {
                        Text("到期时间")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                        Spacer()
                        Text(status.expiryText)
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                    }

                    HStack(spacing: 8) {
                        Button {
                            showResetConfirm = true
                        } label: {
                            Text("已重新签名")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.brand)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(Capsule().fill(Color.brand.opacity(0.10)))
                                .overlay(Capsule().strokeBorder(Color.brand.opacity(0.35), lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        Button {
                            showHelp = true
                        } label: {
                            Text("怎么续签？")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.textMuted)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(Capsule().fill(Color.surface2))
                        }
                        .buttonStyle(.plain)

                        Spacer()
                    }

                    Toggle(isOn: Binding(
                        get: { store.data.prefs.signingReminderOn },
                        set: { newValue in
                            store.data.prefs.signingReminderOn = newValue
                            SigningClock.syncReminder(enabled: newValue)
                        }
                    )) {
                        Text("到期前 1 天提醒我")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.textPrimary)
                    }
                    .tint(Color.brand)

                    Text("免费账号签名的 App 每 7 天要重签；重新签名安装或点「已重新签名」会重新计时。")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .confirmationDialog("已重新签名？", isPresented: $showResetConfirm, titleVisibility: .visible) {
            Button("已重新签名，重置为 7 天") {
                clock.reset(enabled: store.data.prefs.signingReminderOn)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("倒计时将重置为 7 天，并重新安排到期前 1 天的提醒")
        }
        .alert("怎么续签", isPresented: $showHelp) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("用 Sideloadly / AltStore / 自己的证书对同一个 ipa 重新签名并覆盖安装，数据不会丢；重装后打开 App 会自动识别新的安装时间。也可以在倒计时卡片里点「已重新签名」手动重置。")
        }
    }
}
