import Foundation
import UserNotifications

enum NotificationScheduler {
    private static let dailyID = "stepmark.daily"
    private static let planPrefix = "stepmark.plan."

    /// 按当前数据重建每日提醒与计划提醒；签名到期提醒使用独立标识，不会被一起清掉
    static func rebuild(data: AppData, completion: (() -> Void)? = nil) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if granted {
                        schedule(data: data, center: center, completion: completion)
                    } else {
                        removeOwnPending(center: center)
                        SigningClock.clearReminder()
                        DispatchQueue.main.async { completion?() }
                    }
                }
            case .authorized, .provisional, .ephemeral:
                schedule(data: data, center: center, completion: completion)
            default:
                removeOwnPending(center: center)
                SigningClock.clearReminder()
                DispatchQueue.main.async { completion?() }
            }
        }
    }

    /// 只移除本 App 自己排的每日 / 计划提醒
    private static func removeOwnPending(center: UNUserNotificationCenter) {
        center.getPendingNotificationRequests { pending in
            let ids = pending.map { $0.identifier }.filter { $0 == dailyID || $0.hasPrefix(planPrefix) }
            if !ids.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: ids)
            }
        }
    }

    private static func schedule(data: AppData, center: UNUserNotificationCenter, completion: (() -> Void)?) {
        center.getPendingNotificationRequests { pending in
            let own = pending.map { $0.identifier }.filter { $0 == dailyID || $0.hasPrefix(planPrefix) }
            if !own.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: own)
            }

            var requests: [UNNotificationRequest] = []

            if data.prefs.dailyReminderOn {
                var comps = DateComponents()
                comps.hour = data.prefs.dailyReminderHour
                comps.minute = data.prefs.dailyReminderMinute
                let content = UNMutableNotificationContent()
                content.title = "该锻炼啦"
                content.body = data.prefs.reminderText
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                requests.append(UNNotificationRequest(identifier: dailyID, content: content, trigger: trigger))
            }

            for plan in data.plans where plan.isEnabled && plan.remindOn {
                if let oneOff = plan.oneOffDate {
                    var comps = Calendar.current.dateComponents([.year, .month, .day], from: oneOff)
                    comps.hour = plan.remindHour
                    comps.minute = plan.remindMinute
                    guard let fireDate = Calendar.current.date(from: comps), fireDate > Date() else { continue }
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    let id = "\(planPrefix)\(plan.id.uuidString).once"
                    requests.append(UNNotificationRequest(identifier: id, content: planContent(plan), trigger: trigger))
                } else {
                    for wd in plan.weekdays.sorted() {
                        var comps = DateComponents()
                        // ISO 周一=1 … 周日=7 → UNCalendar weekday 周日=1 … 周六=7
                        comps.weekday = (wd == 7 ? 1 : wd + 1)
                        comps.hour = plan.remindHour
                        comps.minute = plan.remindMinute
                        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                        let id = "\(planPrefix)\(plan.id.uuidString).\(wd)"
                        requests.append(UNNotificationRequest(identifier: id, content: planContent(plan), trigger: trigger))
                    }
                }
            }

            // iOS 最多 64 条待定通知，留余量取前 60 条
            for req in requests.prefix(60) {
                center.add(req)
            }

            // 签名到期前 1 天提醒（已授权通知才会挂，不弹权限框）
            SigningClock.syncReminder(enabled: data.prefs.signingReminderOn)

            DispatchQueue.main.async { completion?() }
        }
    }

    private static func planContent(_ plan: PlanItem) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "该锻炼啦：\(plan.type.title)"
        content.body = "\(plan.target.displayLabel) · 达到目标自动打卡"
        content.sound = .default
        return content
    }
}
