import SwiftUI
import UserNotifications
import UIKit

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var notifStatus = "…"

    private var totalDistance: Double {
        store.data.sessions.reduce(0) { $0 + $1.distanceMeters }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.appBg.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        ScreenHeader("我的") {
                            IconButton(systemName: "bell") { openSettings() }
                        }
                        profileCard
                        SigningStatusCard()
                        groupLabel("目标")
                        goalCard
                        groupLabel("提醒")
                        reminderCard
                        otherCard
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task { await loadNotifStatus() }
        .onChange(of: store.data.prefs.dailyReminderOn) { _ in
            NotificationScheduler.rebuild(data: store.data)
        }
        .onChange(of: store.data.prefs.dailyReminderHour) { _ in
            NotificationScheduler.rebuild(data: store.data)
        }
        .onChange(of: store.data.prefs.dailyReminderMinute) { _ in
            NotificationScheduler.rebuild(data: store.data)
        }
    }

    // MARK: - 个人卡

    private var profileCard: some View {
        Card(padding: 14) {
            HStack(spacing: 12) {
                Text("步")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(Color.ink)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color.brandGradient))
                VStack(alignment: .leading, spacing: 2) {
                    Text("健身达人")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                    Text("已坚持 \(store.data.streakDays) 天 · 累计 \(Fmt.km(totalDistance, decimals: 1)) km")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                }
                Spacer(minLength: 0)
                Pill(text: "Lv.\(store.level)")
            }
        }
    }

    private func groupLabel(_ text: String) -> some View {
        HStack {
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.textMuted)
            Spacer()
        }
        .padding(.top, 2)
    }

    // MARK: - 目标

    private var goalCard: some View {
        Card(padding: 14) {
            VStack(spacing: 0) {
                goalRow(
                    "每日步数目标",
                    value: "\(store.data.prefs.dailyStepGoal) 步",
                    amount: Binding(
                        get: { Double(store.data.prefs.dailyStepGoal) },
                        set: { store.data.prefs.dailyStepGoal = Int($0) }
                    ),
                    range: 1000...50000,
                    step: 500
                )
                Hairline()
                goalRow(
                    "每日活动时长",
                    value: "\(store.data.prefs.dailyMinutesGoal) 分钟",
                    amount: Binding(
                        get: { Double(store.data.prefs.dailyMinutesGoal) },
                        set: { store.data.prefs.dailyMinutesGoal = Int($0) }
                    ),
                    range: 10...300,
                    step: 5
                )
                Hairline()
                goalRow(
                    "身高",
                    value: "\(Int(store.data.prefs.heightCm)) cm",
                    amount: Binding(
                        get: { store.data.prefs.heightCm },
                        set: { store.data.prefs.heightCm = $0 }
                    ),
                    range: 120...230,
                    step: 1
                )
                Hairline()
                goalRow(
                    "体重",
                    value: String(format: "%.1f kg", store.data.prefs.weightKg),
                    amount: Binding(
                        get: { store.data.prefs.weightKg },
                        set: { store.data.prefs.weightKg = $0 }
                    ),
                    range: 30...200,
                    step: 0.5
                )
            }
        }
    }

    private func goalRow(
        _ title: String,
        value: String,
        amount: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        Stepper(value: amount, in: range, step: step) {
            HStack {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                Text(value)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.textMuted)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 8)
        .tint(Color.brand)
    }

    // MARK: - 提醒

    private var reminderCard: some View {
        Card(padding: 14) {
            VStack(spacing: 8) {
                Toggle(isOn: $store.data.prefs.dailyReminderOn) {
                    Text("每日锻炼提醒")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.textPrimary)
                }
                .tint(Color.brand)
                Hairline()
                DatePicker("提醒时间", selection: reminderTimeBinding, displayedComponents: .hourAndMinute)
                    .font(.system(size: 13))
                Hairline()
                HStack {
                    Text("提醒文案")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.textPrimary)
                    Spacer()
                    TextField("提醒文案", text: $store.data.prefs.reminderText)
                        .multilineTextAlignment(.trailing)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.textMuted)
                        .submitLabel(.done)
                        .onSubmit {
                            NotificationScheduler.rebuild(data: store.data)
                        }
                }
                Hairline()
                Button {
                    openSettings()
                } label: {
                    HStack {
                        Text("通知权限")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.textPrimary)
                        Spacer()
                        Text(notifStatus)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(notifStatus == "已开启" ? Color.brand : Color.warn)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var reminderTimeBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(
                    bySettingHour: store.data.prefs.dailyReminderHour,
                    minute: store.data.prefs.dailyReminderMinute,
                    second: 0,
                    of: Date()
                ) ?? Date()
            },
            set: { newValue in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                store.data.prefs.dailyReminderHour = comps.hour ?? 19
                store.data.prefs.dailyReminderMinute = comps.minute ?? 0
            }
        )
    }

    // MARK: - 其他

    private var otherCard: some View {
        Card(padding: 14) {
            VStack(spacing: 0) {
                NavigationLink {
                    BadgeWallView()
                } label: {
                    rowLabel("徽章墙", trailing: "\(store.data.badges.count) 枚 ›")
                }
                .buttonStyle(.plain)
                Hairline()
                ShareLink(item: store.exportCSV()) {
                    rowLabel("导出数据（CSV）", trailing: "›")
                }
                .buttonStyle(.plain)
                Hairline()
                NavigationLink {
                    AboutView()
                } label: {
                    rowLabel("关于步迹", trailing: "\(AppVersion.display) ›")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func rowLabel(_ title: String, trailing: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Color.textPrimary)
            Spacer()
            Text(trailing)
                .font(.system(size: 12))
                .foregroundStyle(Color.textMuted)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    // MARK: - 工具

    private func loadNotifStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let text: String
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: text = "已开启"
        case .denied: text = "已关闭"
        case .notDetermined: text = "未请求"
        @unknown default: text = "未知"
        }
        DispatchQueue.main.async {
            notifStatus = text
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - 关于页

struct AboutView: View {
    var body: some View {
        ZStack {
            Color.appBg.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    VStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(Color.brandGradient)
                                .frame(width: 64, height: 64)
                            Image(systemName: "checkmark")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(Color.ink)
                        }
                        Text("步迹 StepMark")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Color.textPrimary)
                        Text(AppVersion.display)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.brand)
                            .monospacedDigit()
                        Text("构建号 \(AppVersion.build)")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)

                    Card(padding: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("版本号规则")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.textPrimary)
                            ruleRow("大更改", "第一位 +1，后两位归零（1.2.3 → 2.0.0）")
                            ruleRow("中更改", "第二位 +1，第三位归零（1.2.3 → 1.3.0）")
                            ruleRow("小更改", "第三位 +1（1.2.3 → 1.2.4）")
                            Text("版本号由构建流程实时注入，显示的是当前安装包的实际版本。")
                                .font(.system(size: 10))
                                .foregroundStyle(Color.textMuted)
                        }
                    }

                    Card(padding: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("关于步迹")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.textPrimary)
                            Text("每日步数目标 · 实时步幅 / 步频 / 配速 · 达标自动打卡 · 加练奖励 · 每周计划与本地提醒。")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(18)
            }
        }
        .navigationTitle("关于步迹")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func ruleRow(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Pill(text: title)
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(Color.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 徽章墙

struct BadgeWallView: View {
    @EnvironmentObject var store: AppStore

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        ZStack {
            Color.appBg.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    Text("已解锁 \(store.data.badges.count) / \(BadgeID.allCases.count) 枚")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(BadgeID.allCases, id: \.self) { badge in
                            badgeCard(badge)
                        }
                    }
                }
                .padding(18)
            }
        }
        .navigationTitle("徽章墙")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func badgeCard(_ badge: BadgeID) -> some View {
        let unlocked = store.data.badges.contains(badge.rawValue)
        return VStack(alignment: .leading, spacing: 8) {
            Image(systemName: badge.symbol)
                .font(.system(size: 24))
                .foregroundStyle(unlocked ? Color.warn : Color.textMuted.opacity(0.5))
            Text(badge.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(unlocked ? Color.textPrimary : Color.textMuted)
            Text(badge.detail)
                .font(.system(size: 10))
                .foregroundStyle(Color.textMuted)
                .lineLimit(2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.surface))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(unlocked ? Color.warn.opacity(0.35) : Color.hairline, lineWidth: 1)
        )
        .opacity(unlocked ? 1 : 0.75)
    }
}
