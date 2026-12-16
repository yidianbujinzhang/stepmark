import Foundation
import SwiftUI
import Combine

final class AppStore: ObservableObject {
    @Published var data: AppData

    private let fileURL: URL
    private var cancellable: AnyCancellable?

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    // MARK: - 生命周期

    init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("StepMark", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("store.json")
        self.fileURL = url

        if let raw = try? Data(contentsOf: url),
           let loaded = try? Self.decoder.decode(AppData.self, from: raw) {
            self.data = loaded
        } else {
            self.data = AppData()
        }
        // @Published 在 willSet 阶段发出新值，这里用收到的 newValue 落盘
        cancellable = $data.dropFirst().sink { [weak self] newValue in
            self?.persist(newValue)
        }
        // 清理非今日的加练计数，避免文件无限增长
        let todayKey = Fmt.dayKey(Date())
        data.dailyBonusTiersByDay = data.dailyBonusTiersByDay.filter { $0.key == todayKey }
        data.streakDays = computeStreak()
        save()
    }

    // MARK: - 持久化

    func save() {
        persist(data)
    }

    private func persist(_ value: AppData) {
        do {
            let encoded = try Self.encoder.encode(value)
            try encoded.write(to: fileURL, options: .atomic)
        } catch {
            print("StepMark persist error: \(error)")
        }
    }

    // MARK: - 查询

    var hasCheckedInToday: Bool {
        data.checkIns.contains { Calendar.current.isDateInToday($0.day) }
    }

    var todayCheckIn: CheckIn? {
        data.checkIns.first { Calendar.current.isDateInToday($0.day) }
    }

    var energyTotal: Int {
        data.energyEntries.reduce(0) { $0 + $1.amount }
    }

    var level: Int {
        energyTotal / RewardRules.levelUnit + 1
    }

    func bonusTiersUsedToday() -> Int {
        data.dailyBonusTiersByDay[Fmt.dayKey(Date())] ?? 0
    }

    func isPlanCompletedToday(_ plan: PlanItem) -> Bool {
        let cal = Calendar.current
        return data.sessions.contains {
            cal.isDate($0.start, inSameDayAs: Date()) && $0.planID == plan.id && $0.autoCheckedIn
        }
    }

    // MARK: - 打卡

    /// 达标自动打卡：每天只记一次；自动打卡才发基础能量与「首战告捷」
    @discardableResult
    func recordAutoCheckIn(planID: UUID?) -> CheckIn? {
        guard !hasCheckedInToday else { return nil }
        let now = Date()
        let kind: CheckInKind = planID == nil ? .autoDailyGoal : .autoPlan
        var newBadges: [String] = []
        if addBadge(.firstCheckIn) {
            newBadges.append(BadgeID.firstCheckIn.rawValue)
        }
        let checkIn = CheckIn(
            id: UUID(),
            day: Calendar.current.startOfDay(for: now),
            time: now,
            kind: kind,
            planID: planID,
            baseEnergy: RewardRules.baseAutoEnergy,
            bonusEnergy: 0,
            unlockedBadges: newBadges
        )
        data.checkIns.append(checkIn)
        data.energyEntries.append(
            EnergyEntry(id: UUID(), at: now, amount: RewardRules.baseAutoEnergy, reason: "autoCheckIn")
        )
        refreshStreak()
        save()
        return checkIn
    }

    /// 手动快速打卡：计连续打卡，但不发能量、不计首战告捷
    @discardableResult
    func recordManualCheckIn() -> CheckIn? {
        guard !hasCheckedInToday else { return nil }
        let now = Date()
        let checkIn = CheckIn(
            id: UUID(),
            day: Calendar.current.startOfDay(for: now),
            time: now,
            kind: .manual,
            planID: nil,
            baseEnergy: 0,
            bonusEnergy: 0,
            unlockedBadges: []
        )
        data.checkIns.append(checkIn)
        refreshStreak()
        save()
        return checkIn
    }

    /// 手动补录一条运动记录（并尝试手动打卡）
    @discardableResult
    func addManualSession(type: WorkoutType, minutes: Int, steps: Int) -> WorkoutSession {
        let strideMeters = type.strideFactor * data.prefs.heightCm / 100
        let meters = Double(steps) * strideMeters
        let kcal = type.met * data.prefs.weightKg * (Double(minutes) / 60)
        let now = Date()
        let session = WorkoutSession(
            id: UUID(),
            start: now,
            duration: Double(minutes) * 60,
            type: type,
            steps: steps,
            distanceMeters: meters,
            avgStrideCm: strideMeters * 100,
            avgCadence: minutes > 0 ? Double(steps) / Double(minutes) : 0,
            calories: kcal,
            planID: nil,
            reachedTargetAt: nil,
            autoCheckedIn: false,
            checkInKind: .manual,
            bonusTiersEarned: 0,
            bonusEnergy: 0,
            unlockedBadges: [],
            samples: []
        )
        _ = recordManualCheckIn()
        return recordSession(session)
    }

    // MARK: - 加练奖励

    /// 每满一档 +5 能量，单日封顶 3 档
    @discardableResult
    func awardBonusEnergy() -> Bool {
        let key = Fmt.dayKey(Date())
        let used = data.dailyBonusTiersByDay[key] ?? 0
        guard used < RewardRules.dailyBonusCap else { return false }
        data.dailyBonusTiersByDay[key] = used + 1
        data.energyEntries.append(
            EnergyEntry(id: UUID(), at: Date(), amount: RewardRules.bonusAmount, reason: "bonus")
        )
        return true
    }

    // MARK: - 记录

    @discardableResult
    func recordSession(_ session: WorkoutSession) -> WorkoutSession {
        var s = session
        var newBadges: [String] = []

        if s.duration >= 3600, addBadge(.hourClub) {
            newBadges.append(BadgeID.hourClub.rawValue)
        }
        if s.distanceMeters >= 10_000, addBadge(.tenK) {
            newBadges.append(BadgeID.tenK.rawValue)
        }
        let cal = Calendar.current
        let existingToday = data.sessions
            .filter { cal.isDate($0.start, inSameDayAs: s.start) }
            .reduce(0) { $0 + $1.steps }
        if existingToday + s.steps >= 15_000, addBadge(.steps15k) {
            newBadges.append(BadgeID.steps15k.rawValue)
        }

        s.unlockedBadges = newBadges
        data.sessions.append(s)
        save()
        return s
    }

    func deleteSession(_ id: UUID) {
        data.sessions.removeAll { $0.id == id }
        save()
    }

    // MARK: - 连续打卡

    func refreshStreak() {
        let streak = computeStreak()
        data.streakDays = streak
        let milestones: [(BadgeID, Int)] = [
            (.streak3, 3), (.streak7, 7), (.streak14, 14), (.streak30, 30)
        ]
        for (badge, threshold) in milestones where streak >= threshold {
            if addBadge(badge), let bonus = RewardRules.streakBonus[threshold] {
                data.energyEntries.append(
                    EnergyEntry(id: UUID(), at: Date(), amount: bonus, reason: "streak")
                )
            }
        }
    }

    private func computeStreak() -> Int {
        let cal = Calendar.current
        var days = Set(data.checkIns.map { cal.startOfDay(for: $0.day) })
        guard !days.isEmpty else { return 0 }
        var cursor = cal.startOfDay(for: Date())
        if !days.contains(cursor) {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: cursor),
                  days.contains(yesterday) else { return 0 }
            cursor = yesterday
        }
        var count = 0
        while days.contains(cursor) {
            count += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return count
    }

    // MARK: - 徽章

    @discardableResult
    private func addBadge(_ badge: BadgeID) -> Bool {
        let raw = badge.rawValue
        if data.badges.contains(raw) { return false }
        data.badges.append(raw)
        return true
    }

    // MARK: - 统计

    func monthlyPlanStats() -> (done: Int, total: Int) {
        let cal = Calendar.current
        let now = Date()
        guard let interval = cal.dateInterval(of: .month, for: now) else { return (0, 0) }
        let today = cal.startOfDay(for: now)
        var total = 0
        var done = 0
        var day = interval.start
        while day <= today {
            let dayPlans = data.plans.filter { $0.isEnabled && $0.occurs(on: day) }
            for p in dayPlans {
                total += 1
                if data.sessions.contains(where: {
                    cal.isDate($0.start, inSameDayAs: day) && $0.planID == p.id && $0.autoCheckedIn
                }) {
                    done += 1
                }
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return (done, total)
    }

    func exportCSV() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        var lines = ["date,type,duration_min,steps,distance_km,avg_stride_cm,avg_cadence,kcal,auto_checked_in"]
        for s in data.sessions.sorted(by: { $0.start < $1.start }) {
            let dur = String(format: "%.1f", s.duration / 60)
            let dist = String(format: "%.3f", s.distanceMeters / 1000)
            let stride = String(format: "%.1f", s.avgStrideCm)
            let cadence = String(format: "%.1f", s.avgCadence)
            let kcal = String(format: "%.0f", s.calories)
            let auto = s.autoCheckedIn ? "yes" : "no"
            lines.append("\(f.string(from: s.start)),\(s.type.title),\(dur),\(s.steps),\(dist),\(stride),\(cadence),\(kcal),\(auto)")
        }
        return lines.joined(separator: "\n")
    }
}
