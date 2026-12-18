import Foundation

// MARK: - 运动类型

enum WorkoutType: String, Codable, CaseIterable, Identifiable {
    case walk, briskWalk, jog, cycle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .walk: return "步行"
        case .briskWalk: return "快走"
        case .jog: return "慢跑"
        case .cycle: return "骑行"
        }
    }

    var emoji: String {
        switch self {
        case .walk: return "👣"
        case .briskWalk: return "🚶"
        case .jog: return "🏃"
        case .cycle: return "🚴"
        }
    }

    /// 代谢当量，用于估算消耗
    var met: Double {
        switch self {
        case .walk: return 3.5
        case .briskWalk: return 4.3
        case .jog: return 7.0
        case .cycle: return 6.8
        }
    }

    /// 无传感器距离时按身高估算步幅的系数
    var strideFactor: Double {
        switch self {
        case .walk: return 0.415
        case .briskWalk: return 0.43
        case .jog: return 0.45
        case .cycle: return 0.40
        }
    }
}

// MARK: - 目标

enum TargetKind: String, Codable, CaseIterable {
    case duration, steps, distance
}

enum PlanTarget: Codable, Equatable, Hashable {
    case duration(minutes: Int)
    case steps(Int)
    case distance(km: Double)

    var kind: TargetKind {
        switch self {
        case .duration: return .duration
        case .steps: return .steps
        case .distance: return .distance
        }
    }

    var displayLabel: String {
        switch self {
        case .duration(let m): return "\(m) 分钟"
        case .steps(let s): return "\(s.formatted()) 步"
        case .distance(let km): return String(format: "%.1f km", km)
        }
    }
}

// MARK: - 计划

struct PlanItem: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var type: WorkoutType = .jog
    var target: PlanTarget = .duration(minutes: 30)
    var weekdays: Set<Int> = []
    var oneOffDate: Date? = nil
    var remindOn: Bool = true
    var remindHour: Int = 19
    var remindMinute: Int = 0
    var isEnabled: Bool = true

    /// weekdays 使用 ISO 周几：1 = 周一 ... 7 = 周日
    func occurs(on date: Date, calendar: Calendar = .current) -> Bool {
        if let oneOffDate {
            return calendar.isDate(oneOffDate, inSameDayAs: date)
        }
        guard !weekdays.isEmpty else { return false }
        let w = calendar.component(.weekday, from: date)
        let iso = (w + 5) % 7 + 1
        return weekdays.contains(iso)
    }
}

// MARK: - 偏好

struct UserPrefs: Codable {
    var dailyStepGoal: Int = 8000
    var dailyMinutesGoal: Int = 30
    var heightCm: Double = 175
    var weightKg: Double = 68
    var dailyReminderOn: Bool = true
    var dailyReminderHour: Int = 19
    var dailyReminderMinute: Int = 0
    var reminderText: String = "该锻炼啦，今天别偷懒"
    var keepScreenOn: Bool = true
    var signingReminderOn: Bool = true

    init() {}

    enum CodingKeys: String, CodingKey {
        case dailyStepGoal, dailyMinutesGoal, heightCm, weightKg
        case dailyReminderOn, dailyReminderHour, dailyReminderMinute, reminderText
        case keepScreenOn, signingReminderOn
    }

    /// 手写解码 + decodeIfPresent：以后新增字段也不会让旧 store.json 解码失败
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dailyStepGoal = try c.decodeIfPresent(Int.self, forKey: .dailyStepGoal) ?? 8000
        dailyMinutesGoal = try c.decodeIfPresent(Int.self, forKey: .dailyMinutesGoal) ?? 30
        heightCm = try c.decodeIfPresent(Double.self, forKey: .heightCm) ?? 175
        weightKg = try c.decodeIfPresent(Double.self, forKey: .weightKg) ?? 68
        dailyReminderOn = try c.decodeIfPresent(Bool.self, forKey: .dailyReminderOn) ?? true
        dailyReminderHour = try c.decodeIfPresent(Int.self, forKey: .dailyReminderHour) ?? 19
        dailyReminderMinute = try c.decodeIfPresent(Int.self, forKey: .dailyReminderMinute) ?? 0
        reminderText = try c.decodeIfPresent(String.self, forKey: .reminderText) ?? "该锻炼啦，今天别偷懒"
        keepScreenOn = try c.decodeIfPresent(Bool.self, forKey: .keepScreenOn) ?? true
        signingReminderOn = try c.decodeIfPresent(Bool.self, forKey: .signingReminderOn) ?? true
    }
}

// MARK: - 会话

struct SessionSample: Codable, Hashable {
    var t: Double
    var strideCm: Double?
    var cadence: Double?
}

/// 轨迹点（时间秒 + 经纬度）
struct TrackPoint: Codable, Hashable {
    var t: Double
    var lat: Double
    var lon: Double
}

enum CheckInKind: String, Codable {
    case autoPlan, autoDailyGoal, manual
}

struct WorkoutSession: Codable, Identifiable {
    var id: UUID = UUID()
    var start: Date = Date()
    var duration: TimeInterval = 0
    var type: WorkoutType = .jog
    var steps: Int = 0
    var distanceMeters: Double = 0
    var avgStrideCm: Double = 0
    var avgCadence: Double = 0
    var calories: Double = 0
    var planID: UUID? = nil
    var reachedTargetAt: Date? = nil
    var autoCheckedIn: Bool = false
    var checkInKind: CheckInKind? = nil
    var bonusTiersEarned: Int = 0
    var bonusEnergy: Int = 0
    var unlockedBadges: [String] = []
    var samples: [SessionSample] = []
    var track: [TrackPoint]? = nil
}

// MARK: - 打卡 / 能量

struct CheckIn: Codable, Identifiable {
    var id: UUID = UUID()
    var day: Date
    var time: Date
    var kind: CheckInKind
    var planID: UUID? = nil
    var baseEnergy: Int
    var bonusEnergy: Int = 0
    var unlockedBadges: [String] = []
}

struct EnergyEntry: Codable, Identifiable {
    var id: UUID = UUID()
    var at: Date
    var amount: Int
    var reason: String
}

// MARK: - 奖励规则

enum RewardRules {
    static let baseAutoEnergy = 10
    static let bonusAmount = 5
    static let dailyBonusCap = 3
    static let levelUnit = 100
    static let perTimeTierSec = 5 * 60
    static let perStepTier = 1_000
    static let perDistanceTierMeters = 500.0
    static let streakBonus: [Int: Int] = [3: 5, 7: 10, 14: 20, 30: 50]
    static let dailyMinutesSoftCap = 120
}

enum BadgeID: String, Codable, CaseIterable {
    case firstCheckIn, streak3, streak7, streak14, streak30, hourClub, steps15k, tenK

    var title: String {
        switch self {
        case .firstCheckIn: return "首战告捷"
        case .streak3: return "三日成习"
        case .streak7: return "七日不辍"
        case .streak14: return "半月坚持"
        case .streak30: return "月度王者"
        case .hourClub: return "一小时俱乐部"
        case .steps15k: return "万五"
        case .tenK: return "十公里"
        }
    }

    var detail: String {
        switch self {
        case .firstCheckIn: return "第一次自动打卡"
        case .streak3: return "连续打卡 3 天"
        case .streak7: return "连续打卡 7 天"
        case .streak14: return "连续打卡 14 天"
        case .streak30: return "连续打卡 30 天"
        case .hourClub: return "单次运动满 60 分钟"
        case .steps15k: return "单日步数达到 15,000"
        case .tenK: return "单次运动达到 10 km"
        }
    }

    var symbol: String {
        switch self {
        case .firstCheckIn: return "checkmark.seal.fill"
        case .streak3, .streak7, .streak14, .streak30: return "flame.fill"
        case .hourClub: return "clock.fill"
        case .steps15k: return "figure.walk"
        case .tenK: return "map.fill"
        }
    }
}

// MARK: - 本地数据根

struct AppData: Codable {
    var sessions: [WorkoutSession] = []
    var plans: [PlanItem] = []
    var prefs: UserPrefs = UserPrefs()
    var checkIns: [CheckIn] = []
    var energyEntries: [EnergyEntry] = []
    var badges: [String] = []
    var streakDays: Int = 0
    var dailyBonusTiersByDay: [String: Int] = [:]
}
