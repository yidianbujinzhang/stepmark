import Foundation
import CoreMotion
import CoreLocation
import UIKit

final class LiveSessionEngine: NSObject, ObservableObject {
    // 实时指标
    @Published var isRunning = false
    @Published var isPaused = false
    @Published var elapsed: TimeInterval = 0
    @Published var steps: Int = 0
    @Published var distanceMeters: Double = 0
    @Published var currentStrideCm: Double?
    @Published var currentCadence: Double?
    @Published var currentPaceSecondsPerKm: Double?
    @Published var strideHistory: [Double] = []
    @Published var cadenceHistory: [Double] = []

    // 目标 / 奖励
    @Published var reachedTarget = false
    @Published var autoCheckedInThisSession = false
    @Published var sessionType: WorkoutType = .jog
    @Published var activePlan: PlanItem?
    @Published var bonusTiersToday: Int = 0
    @Published var bonusToast: Int?
    @Published var track: [TrackPoint] = []
    @Published var locationDenied = false

    // 状态
    @Published var finishedSession: WorkoutSession?
    @Published var motionDenied = false
    @Published var motionAvailable = true

    private let store: AppStore
    private let pedometer = CMPedometer()
    private let locationManager = CLLocationManager()
    private var timer: Timer?

    private var sessionID = UUID()
    private var sessionStart = Date()
    private var offsetSteps = 0
    private var offsetDistance = 0.0
    private var baseDailySteps = 0

    private var samples: [(t: Double, steps: Int, distance: Double)] = []
    private var sessionSamples: [SessionSample] = []
    private var lastSessionSampleT = -10

    private var targetKind: TargetKind = .steps
    private var targetValue: Double = 0
    private var emaStride: Double?
    private var emaCadence: Double?
    private var sessionBonusTiers = 0
    private var sessionBonusEnergy = 0
    private var reachedAt: Date?
    private var toastStamp = UUID()

    init(store: AppStore) {
        self.store = store
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 3
        locationManager.activityType = .fitness
        locationManager.allowsBackgroundLocationUpdates = false
    }

    // MARK: - 计算属性

    var calories: Double {
        sessionType.met * store.data.prefs.weightKg * (elapsed / 3600)
    }

    var targetProgress: Double {
        guard targetValue > 0 else { return 0 }
        return max(0, min(1, currentTargetValue / targetValue))
    }

    private var currentTargetValue: Double {
        switch targetKind {
        case .duration: return elapsed
        case .steps: return Double(steps + baseDailySteps)
        case .distance: return distanceMeters
        }
    }

    var targetCaption: String {
        if let plan = activePlan {
            return "\(plan.type.title) \(plan.target.displayLabel)"
        }
        return "每日 \(store.data.prefs.dailyStepGoal) 步"
    }

    var reachedBannerTitle: String {
        autoCheckedInThisSession
            ? "打卡成功！基础奖励 +\(RewardRules.baseAutoEnergy) 能量"
            : "目标已达成 · 今日已打卡"
    }

    var bonusUnitDescription: String {
        switch targetKind {
        case .duration: return "每多练 5 分钟 +5 能量"
        case .steps: return "每多走 1,000 步 +5 能量"
        case .distance: return "每多跑 0.5 km +5 能量"
        }
    }

    var bonusNextDescription: String {
        guard reachedTarget else { return "" }
        if bonusTiersToday >= RewardRules.dailyBonusCap { return "加练奖励已拿满" }
        let extra = currentTargetValue - targetValue
        guard extra >= 0 else { return "" }
        let unit: Double
        switch targetKind {
        case .duration: unit = Double(RewardRules.perTimeTierSec)
        case .steps: unit = Double(RewardRules.perStepTier)
        case .distance: unit = RewardRules.perDistanceTierMeters
        }
        let remainder = extra.truncatingRemainder(dividingBy: unit)
        let remaining = remainder <= 0.0001 ? unit : (unit - remainder)
        switch targetKind {
        case .duration:
            let secs = Int(remaining.rounded(.up))
            return String(format: "再练 %d:%02d 得 +%d", secs / 60, secs % 60, RewardRules.bonusAmount)
        case .steps:
            return "再走 \(Int(remaining.rounded(.up))) 步 得 +\(RewardRules.bonusAmount)"
        case .distance:
            return String(format: "再跑 %.2f km 得 +%d", remaining / 1000, RewardRules.bonusAmount)
        }
    }

    // MARK: - 控制

    func start(type: WorkoutType, plan: PlanItem?) {
        timer?.invalidate()
        timer = nil
        pedometer.stopUpdates()

        sessionID = UUID()
        sessionStart = Date()
        sessionType = type
        activePlan = plan

        elapsed = 0
        steps = 0
        distanceMeters = 0
        currentStrideCm = nil
        currentCadence = nil
        currentPaceSecondsPerKm = nil
        strideHistory = []
        cadenceHistory = []
        samples = []
        sessionSamples = []
        lastSessionSampleT = -10

        isPaused = false
        reachedTarget = false
        autoCheckedInThisSession = false
        finishedSession = nil
        bonusToast = nil
        bonusTiersToday = store.bonusTiersUsedToday()

        emaStride = nil
        emaCadence = nil
        offsetSteps = 0
        offsetDistance = 0
        sessionBonusTiers = 0
        sessionBonusEnergy = 0
        reachedAt = nil
        baseDailySteps = 0
        track = []
        locationDenied = false

        motionAvailable = CMPedometer.isStepCountingAvailable()
        motionDenied = CMPedometer.authorizationStatus() == .denied

        configureTarget()
        if plan == nil {
            loadTodayBaseSteps()
        }

        isRunning = true
        startPedometer(from: sessionStart)
        startLocationUpdates()

        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t

        UIApplication.shared.isIdleTimerDisabled = store.data.prefs.keepScreenOn
    }

    func pause() {
        guard isRunning, !isPaused else { return }
        isPaused = true
        pedometer.stopUpdates()
        locationManager.stopUpdatingLocation()
        offsetSteps = steps
        offsetDistance = distanceMeters
        samples.removeAll()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func resume() {
        guard isRunning, isPaused else { return }
        isPaused = false
        startPedometer(from: Date())
        startLocationUpdates()
    }

    /// 结束并写入记录（调用方需保证 elapsed >= 30）
    func finish() {
        guard isRunning, finishedSession == nil else { return }
        isRunning = false
        isPaused = false
        timer?.invalidate()
        timer = nil
        pedometer.stopUpdates()
        locationManager.stopUpdatingLocation()
        UIApplication.shared.isIdleTimerDisabled = false

        let avgStride = steps > 0 ? distanceMeters / Double(steps) * 100 : 0
        let avgCadence = elapsed > 0 ? Double(steps) / elapsed * 60 : 0
        let kind: CheckInKind? = autoCheckedInThisSession
            ? (activePlan == nil ? .autoDailyGoal : .autoPlan)
            : nil

        let session = WorkoutSession(
            id: sessionID,
            start: sessionStart,
            duration: elapsed,
            type: sessionType,
            steps: steps,
            distanceMeters: distanceMeters,
            avgStrideCm: avgStride,
            avgCadence: avgCadence,
            calories: calories,
            planID: activePlan?.id,
            reachedTargetAt: reachedAt,
            autoCheckedIn: autoCheckedInThisSession,
            checkInKind: kind,
            bonusTiersEarned: sessionBonusTiers,
            bonusEnergy: sessionBonusEnergy,
            unlockedBadges: [],
            samples: sessionSamples,
            track: track.count >= 2 ? track : nil
        )
        finishedSession = store.recordSession(session)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// 放弃 / 不足 30 秒不保存
    func abandon() {
        isRunning = false
        isPaused = false
        timer?.invalidate()
        timer = nil
        pedometer.stopUpdates()
        locationManager.stopUpdatingLocation()
        UIApplication.shared.isIdleTimerDisabled = false
        finishedSession = nil
    }

    func reset() {
        isRunning = false
        isPaused = false
        finishedSession = nil
        elapsed = 0
        steps = 0
        distanceMeters = 0
        reachedTarget = false
        autoCheckedInThisSession = false
        sessionBonusTiers = 0
        sessionBonusEnergy = 0
        bonusTiersToday = store.bonusTiersUsedToday()
        bonusToast = nil
        track = []
        locationDenied = false
        UIApplication.shared.isIdleTimerDisabled = false
    }

    // MARK: - 定位 / 轨迹

    private func startLocationUpdates() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            locationDenied = true
        default:
            locationDenied = false
            locationManager.startUpdatingLocation()
        }
    }

    // MARK: - 目标

    private func configureTarget() {
        if let plan = activePlan {
            switch plan.target {
            case .duration(let minutes):
                targetKind = .duration
                targetValue = Double(minutes) * 60
            case .steps(let count):
                targetKind = .steps
                targetValue = Double(count)
            case .distance(let km):
                targetKind = .distance
                targetValue = km * 1000
            }
        } else {
            targetKind = .steps
            targetValue = Double(store.data.prefs.dailyStepGoal)
        }
    }

    private func loadTodayBaseSteps() {
        guard CMPedometer.isStepCountingAvailable() else { return }
        let start = Calendar.current.startOfDay(for: Date())
        let now = Date()
        pedometer.queryPedometerData(from: start, to: now) { [weak self] data, _ in
            guard let self, let data else { return }
            let base = Int(data.numberOfSteps)
            DispatchQueue.main.async {
                self.baseDailySteps = base
            }
        }
    }

    // MARK: - 传感器

    private func startPedometer(from date: Date) {
        guard motionAvailable else { return }
        pedometer.startUpdates(from: date) { [weak self] data, _ in
            guard let self, let data else { return }
            let newSteps = Int(data.numberOfSteps)
            let newDistance = data.distance?.doubleValue
            DispatchQueue.main.async {
                self.handlePedometerUpdate(steps: newSteps, distance: newDistance)
            }
        }
    }

    private func handlePedometerUpdate(steps newSteps: Int, distance newDistance: Double?) {
        guard isRunning, !isPaused else { return }
        let totalSteps = offsetSteps + newSteps
        let strideMeters = sessionType.strideFactor * store.data.prefs.heightCm / 100
        let totalDistance: Double
        if let d = newDistance {
            totalDistance = offsetDistance + d
        } else {
            totalDistance = Double(totalSteps) * strideMeters
        }
        if totalSteps > steps { steps = totalSteps }
        if totalDistance > distanceMeters { distanceMeters = totalDistance }
        appendSample()
        evaluateTargets()
    }

    /// 每 1 秒走一次的时钟：计时、兜底步频、达标与加练判定、记录采样点
    private func tick() {
        guard isRunning, !isPaused else { return }
        elapsed += 1
        if motionAvailable, CMPedometer.authorizationStatus() == .denied {
            motionDenied = true
        }
        if currentCadence == nil, elapsed >= 3, steps > 0 {
            let fallback = Double(steps) / elapsed * 60
            currentCadence = fallback
            cadenceHistory.append(fallback)
            if cadenceHistory.count > 30 { cadenceHistory.removeFirst() }
        }
        evaluateTargets()
        let t = Int(elapsed)
        if t % 5 == 0, t != lastSessionSampleT {
            lastSessionSampleT = t
            sessionSamples.append(
                SessionSample(t: elapsed, strideCm: currentStrideCm, cadence: currentCadence)
            )
        }
    }

    /// 以 5 秒滑动窗口计算实时步幅 / 步频 / 配速（EMA 平滑 α = 0.3）
    private func appendSample() {
        samples.append((elapsed, steps, distanceMeters))
        samples.removeAll { $0.t < elapsed - 10 }
        let cutoff = elapsed - 5
        let recent = samples.filter { $0.t >= cutoff }
        guard let first = recent.first, let last = recent.last, last.t > first.t else { return }

        let dSteps = Double(last.steps - first.steps)
        let dDist = last.distance - first.distance
        let dt = last.t - first.t

        if dSteps > 0, dDist > 0 {
            let stride = dDist / dSteps * 100
            if stride >= 20, stride <= 200 {
                let smoothed = emaStride.map { $0 * 0.7 + stride * 0.3 } ?? stride
                emaStride = smoothed
                currentStrideCm = smoothed
                strideHistory.append(smoothed)
                if strideHistory.count > 30 { strideHistory.removeFirst() }
            }
        }
        if dSteps > 0, dt > 0 {
            let cadence = dSteps / dt * 60
            if cadence >= 30, cadence <= 260 {
                let smoothed = emaCadence.map { $0 * 0.7 + cadence * 0.3 } ?? cadence
                emaCadence = smoothed
                currentCadence = smoothed
                cadenceHistory.append(smoothed)
                if cadenceHistory.count > 30 { cadenceHistory.removeFirst() }
            }
        }
        if dDist > 0, dt > 0 {
            let speed = dDist / dt
            if speed > 0.2 {
                currentPaceSecondsPerKm = 1000 / speed
            }
        }
    }

    // MARK: - 达标 / 奖励

    private func evaluateTargets() {
        guard isRunning, !isPaused else { return }
        if !reachedTarget, targetValue > 0, currentTargetValue >= targetValue {
            reachedTarget = true
            reachedAt = Date()
            if store.recordAutoCheckIn(planID: activePlan?.id) != nil {
                autoCheckedInThisSession = true
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
        guard reachedTarget else { return }
        evaluateBonus()
    }

    private func evaluateBonus() {
        let extra = currentTargetValue - targetValue
        guard extra > 0 else { return }
        let unit: Double
        switch targetKind {
        case .duration: unit = Double(RewardRules.perTimeTierSec)
        case .steps: unit = Double(RewardRules.perStepTier)
        case .distance: unit = RewardRules.perDistanceTierMeters
        }
        let possible = min(Int(extra / unit), RewardRules.dailyBonusCap)
        while sessionBonusTiers < possible {
            guard store.awardBonusEnergy() else { break }
            sessionBonusTiers += 1
            sessionBonusEnergy += RewardRules.bonusAmount
            bonusTiersToday = store.bonusTiersUsedToday()
            showBonusToast(RewardRules.bonusAmount)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func showBonusToast(_ amount: Int) {
        bonusToast = amount
        let stamp = UUID()
        toastStamp = stamp
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            guard let self, self.toastStamp == stamp else { return }
            self.bonusToast = nil
        }
    }
}

// MARK: - CLLocationManagerDelegate

extension LiveSessionEngine: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.locationDenied = (status == .denied || status == .restricted)
            if self.isRunning, !self.isPaused,
               status == .authorizedWhenInUse || status == .authorizedAlways {
                manager.startUpdatingLocation()
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isRunning, !self.isPaused else { return }
            for loc in locations {
                guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy <= 50 else { continue }
                let point = TrackPoint(t: self.elapsed, lat: loc.coordinate.latitude, lon: loc.coordinate.longitude)
                if let last = self.track.last {
                    let lastLoc = CLLocation(latitude: last.lat, longitude: last.lon)
                    if loc.distance(from: lastLoc) < 3 { continue }
                }
                self.track.append(point)
            }
        }
    }
}
