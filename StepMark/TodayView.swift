import SwiftUI
import CoreMotion

struct TodayView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var engine: LiveSessionEngine

    var onStart: (PlanItem?) -> Void
    var onResume: () -> Void

    @State private var pedometerSteps = 0
    @State private var pedometerDistance = 0.0
    @State private var pedometer = CMPedometer()
    @State private var showQuickCheckIn = false
    @State private var showNewPlan = false
    @State private var showReminder = false
    @State private var showRelax = false

    // MARK: - 数据

    private var todayPlans: [PlanItem] {
        store.data.plans.filter { $0.isEnabled && $0.occurs(on: Date()) }
    }

    private var todaySessions: [WorkoutSession] {
        store.data.sessions.filter { Calendar.current.isDateInToday($0.start) }
    }

    private var liveExtraSteps: Int {
        engine.isRunning && engine.finishedSession == nil ? engine.steps : 0
    }

    private var liveExtraSeconds: TimeInterval {
        engine.isRunning && engine.finishedSession == nil ? engine.elapsed : 0
    }

    private var todaySteps: Int {
        let fromSessions = todaySessions.reduce(0) { $0 + $1.steps } + liveExtraSteps
        return max(pedometerSteps, fromSessions)
    }

    private var goalSteps: Int {
        max(1, store.data.prefs.dailyStepGoal)
    }

    private var progress: Double {
        Double(todaySteps) / Double(goalSteps)
    }

    private var distanceMeters: Double {
        let fromSessions = todaySessions.reduce(0.0) { $0 + $1.distanceMeters }
            + (engine.isRunning && engine.finishedSession == nil ? engine.distanceMeters : 0)
        return max(pedometerDistance, fromSessions)
    }

    private var durationSeconds: TimeInterval {
        todaySessions.reduce(0) { $0 + $1.duration } + liveExtraSeconds
    }

    private var calories: Double {
        todaySessions.reduce(0) { $0 + $1.calories }
            + (engine.isRunning && engine.finishedSession == nil ? engine.calories : 0)
    }

    private var streak: Int {
        store.data.streakDays
    }

    private var weekDays: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let iso = Fmt.isoWeekday(today)
        let monday = cal.date(byAdding: .day, value: -(iso - 1), to: today) ?? today
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }

    private var weekDoneCount: Int {
        let cal = Calendar.current
        return weekDays.filter { day in
            store.data.checkIns.contains { cal.isDate($0.day, inSameDayAs: day) }
        }.count
    }

    private var weekTargetCount: Int {
        let planned = weekDays.filter { day in
            store.data.plans.contains { $0.isEnabled && $0.occurs(on: day) }
        }.count
        return max(planned, weekDoneCount)
    }

    // MARK: - 视图

    var body: some View {
        ZStack {
            Color.appBg.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if engine.isRunning && engine.finishedSession == nil {
                        resumeBanner
                    }
                    ScreenHeader("今天也要动起来", eyebrow: "\(Fmt.greeting()) · \(Fmt.monthDay(Date()))") {
                        IconButton(systemName: "bell") { showReminder = true }
                    }
                    ringCard
                    ctaRow
                    streakCard
                    planSection
                    RelaxEntryCard { showRelax = true }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
        .task { await dailyLoop() }
        .sheet(isPresented: $showQuickCheckIn) {
            QuickCheckInSheet().environmentObject(store)
        }
        .sheet(isPresented: $showNewPlan) {
            PlanEditorView(editing: nil).environmentObject(store)
        }
        .sheet(isPresented: $showReminder) {
            ReminderQuickSheet().environmentObject(store)
        }
        .sheet(isPresented: $showRelax) {
            RelaxHomeView()
        }
    }

    // MARK: - 进行中提示

    private var resumeBanner: some View {
        Button(action: onResume) {
            HStack(spacing: 10) {
                Circle()
                    .fill(Color.brand)
                    .frame(width: 8, height: 8)
                Text("运动进行中 · 点击返回")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.textMuted)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.brand.opacity(0.10)))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.brand.opacity(0.30), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 进度环卡片

    private var ringCard: some View {
        Card {
            VStack(spacing: 10) {
                ZStack {
                    ProgressRing(progress: progress, lineWidth: 14)
                        .frame(width: 188, height: 188)
                    VStack(spacing: 2) {
                        Text(todaySteps.formatted())
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.textPrimary)
                            .monospacedDigit()
                        Text("步 · 目标 \(goalSteps.formatted())")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                    }
                }
                HStack(spacing: 0) {
                    statColumn(value: Fmt.km(distanceMeters), label: "km 距离")
                    VLine()
                    statColumn(value: "\(Int(durationSeconds / 60))", label: "min 时长")
                    VLine()
                    statColumn(value: "\(Int(calories))", label: "kcal 消耗")
                }
            }
        }
    }

    private func statColumn(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Color.textPrimary)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Color.textMuted)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 开始 / 快速打卡

    private var ctaRow: some View {
        HStack(spacing: 10) {
            Button {
                let pending = todayPlans.first(where: { !store.isPlanCompletedToday($0) })
                onStart(pending ?? todayPlans.first)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("开始锻炼")
                }
            }
            .buttonStyle(PrimaryButtonStyle())

            Button("快速打卡") {
                showQuickCheckIn = true
            }
            .buttonStyle(GhostButtonStyle())
        }
    }

    // MARK: - 连续打卡

    private var streakCard: some View {
        Card(padding: 14) {
            VStack(spacing: 10) {
                HStack {
                    HStack(spacing: 5) {
                        Text("🔥").font(.system(size: 14))
                        Text("连续打卡")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)
                        Text("\(streak)")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.brand)
                            .monospacedDigit()
                        Text("天")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)
                    }
                    Spacer()
                    Pill(text: "本周 \(weekDoneCount)/\(weekTargetCount)")
                }
                HStack(spacing: 0) {
                    ForEach(weekDays.indices, id: \.self) { index in
                        weekDot(day: weekDays[index], index: index)
                    }
                }
            }
        }
    }

    private func weekDot(day: Date, index: Int) -> some View {
        let cal = Calendar.current
        let isToday = cal.isDateInToday(day)
        let done = store.data.checkIns.contains { cal.isDate($0.day, inSameDayAs: day) }
        let planned = store.data.plans.contains { $0.isEnabled && $0.occurs(on: day) }

        return VStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(done ? Color.brand.opacity(0.16) : (isToday ? Color.brand.opacity(0.95) : Color.clear))
                if !done {
                    Circle()
                        .strokeBorder(
                            isToday ? Color.clear : (planned ? Color.brand.opacity(0.45) : Color.primary.opacity(0.12)),
                            lineWidth: 1
                        )
                }
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.brand)
                } else if isToday {
                    Text("今")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.ink)
                } else if planned {
                    Circle()
                        .fill(Color.brand2)
                        .frame(width: 5, height: 5)
                }
            }
            .frame(width: 26, height: 26)
            Text(Fmt.weekdayNames[index])
                .font(.system(size: 10))
                .foregroundStyle(isToday ? Color.textPrimary : Color.textMuted)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 今日计划

    @ViewBuilder
    private var planSection: some View {
        if todayPlans.isEmpty {
            Card(padding: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("今日计划")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.textMuted)
                    Text("今天没安排，要不要加一个？")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                    Button("+ 新建计划") { showNewPlan = true }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.brand)
                }
            }
        } else {
            ForEach(todayPlans) { plan in
                todayPlanCard(plan)
            }
        }
    }

    private func todayPlanCard(_ plan: PlanItem) -> some View {
        let done = store.isPlanCompletedToday(plan)
        return Card(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("今日计划")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.textMuted)
                    Spacer()
                    if done {
                        Pill(text: "已自动打卡")
                    } else {
                        Text("达标自动打卡 · \(Fmt.hm(plan.remindHour, plan.remindMinute)) 提醒")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                    }
                }
                HStack(spacing: 10) {
                    Text(plan.type.emoji)
                        .font(.system(size: 17))
                        .frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.warn.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(plan.type.title) \(plan.target.displayLabel)")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)
                        Text("达到目标自动打卡 · 继续练有加练奖励")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if done {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(Color.brand)
                    } else {
                        Button("去开练") { onStart(plan) }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.brand)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Capsule().fill(Color.brand.opacity(0.10)))
                            .overlay(Capsule().strokeBorder(Color.brand.opacity(0.4), lineWidth: 1))
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - 全天步数

    private func dailyLoop() async {
        refreshDaily()
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            refreshDaily()
        }
    }

    private func refreshDaily() {
        guard CMPedometer.isStepCountingAvailable() else { return }
        let start = Calendar.current.startOfDay(for: Date())
        let now = Date()
        pedometer.queryPedometerData(from: start, to: now) { data, _ in
            guard let data else { return }
            let steps = Int(data.numberOfSteps)
            let distance = data.distance?.doubleValue ?? 0
            DispatchQueue.main.async {
                pedometerSteps = steps
                pedometerDistance = distance
            }
        }
    }
}
