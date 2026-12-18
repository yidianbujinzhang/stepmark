import SwiftUI
import UIKit

struct LiveFlowView: View {
    @EnvironmentObject var engine: LiveSessionEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let session = engine.finishedSession {
            SummaryView(session: session) {
                engine.reset()
                dismiss()
            }
        } else {
            LiveView(
                onCollapse: { dismiss() },
                onAbandon: {
                    engine.abandon()
                    dismiss()
                }
            )
        }
    }
}

struct LiveView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var engine: LiveSessionEngine

    var onCollapse: () -> Void
    var onAbandon: () -> Void

    @State private var showAbandonConfirm = false
    @State private var tooShortAlert = false

    var body: some View {
        ZStack {
            Color.appBg.ignoresSafeArea()
            LinearGradient(
                colors: [Color.brand.opacity(0.16), Color.appBg.opacity(0.0)],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()

            VStack(spacing: 10) {
                topBar
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        timerBlock
                        if engine.isPaused {
                            Pill(text: "已暂停", tint: .warn)
                        }
                        ringBlock
                        TrackMapCard(track: engine.track, height: 170, placeholderText: "等待定位…")
                        if engine.reachedTarget {
                            achieveBanner
                        }
                        sparkRow
                        if engine.reachedTarget {
                            rewardCard
                        }
                        miniStats
                        if let tip = currentTip {
                            tipView(tip)
                        }
                    }
                    .padding(.top, 2)
                    .padding(.bottom, 4)
                }
                controls
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 14)

            if let toast = engine.bonusToast {
                VStack {
                    Spacer()
                    Text("加练奖励 +\(toast) 能量")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.ink)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.brand))
                        .padding(.bottom, 110)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: engine.bonusToast)
        .alert("运动不足 30 秒", isPresented: $tooShortAlert) {
            Button("继续运动", role: .cancel) {}
            Button("不保存", role: .destructive) { onAbandon() }
        } message: {
            Text("不足 30 秒的运动不会被记录")
        }
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack {
            Button(action: onCollapse) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.surface))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.hairline, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            Spacer()

            HStack(spacing: 8) {
                Circle()
                    .fill(Color.brand)
                    .frame(width: 8, height: 8)
                Text(engine.reachedTarget ? "加练中" : "\(engine.sessionType.title)中")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
            }

            Spacer()

            Menu {
                Button(role: .destructive) {
                    showAbandonConfirm = true
                } label: {
                    Label("放弃本次运动", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.textPrimary)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.surface))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.hairline, lineWidth: 1)
                    )
            }
        }
        .confirmationDialog("放弃本次运动？", isPresented: $showAbandonConfirm, titleVisibility: .visible) {
            Button("放弃", role: .destructive) { onAbandon() }
            Button("继续运动", role: .cancel) {}
        } message: {
            Text("本次运动数据不会被保存")
        }
    }

    // MARK: - 计时

    private var timerBlock: some View {
        VStack(spacing: 2) {
            Text("已运动时间 · \(engine.targetCaption)")
                .font(.system(size: 11))
                .foregroundStyle(Color.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(Fmt.elapsed(engine.elapsed))
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(Color.textPrimary)
                .monospacedDigit()
        }
    }

    // MARK: - 中央环

    private var ringBlock: some View {
        ZStack {
            ProgressRing(progress: engine.reachedTarget ? 1 : engine.targetProgress, lineWidth: 12)
                .frame(width: 176, height: 176)
            if engine.reachedTarget {
                VStack(spacing: 2) {
                    ZStack {
                        Circle()
                            .fill(Color.brandGradient)
                            .frame(width: 34, height: 34)
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.ink)
                    }
                    Text("已达标")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                    Text("自动打卡成功")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                }
            } else {
                VStack(spacing: 0) {
                    Text("实时配速")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                    Text(Fmt.pace(engine.currentPaceSecondsPerKm))
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                        .monospacedDigit()
                    Text("/km")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                }
            }
        }
    }

    // MARK: - 达标横幅

    private var achieveBanner: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.brand)
                    .frame(width: 30, height: 30)
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.ink)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(engine.reachedBannerTitle)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                Text("\(engine.targetCaption) 已达成 · 继续练可拿加练奖励")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.brand.opacity(0.10)))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.brand.opacity(0.30), lineWidth: 1)
        )
    }

    // MARK: - 实时步幅 / 步频

    private var sparkRow: some View {
        HStack(spacing: 10) {
            sparkCard(
                title: "实时步幅",
                value: engine.currentStrideCm.map { String(format: "%.0f", $0) } ?? "—",
                unit: "cm",
                values: engine.strideHistory,
                color: .brand
            )
            sparkCard(
                title: "实时步频",
                value: engine.currentCadence.map { String(format: "%.0f", $0) } ?? "—",
                unit: "步/分",
                values: engine.cadenceHistory,
                color: .brand2
            )
        }
    }

    private func sparkCard(title: String, value: String, unit: String, values: [Double], color: Color) -> some View {
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.textMuted)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(value)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                        .monospacedDigit()
                    Text(unit)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                }
                Sparkline(values: values, color: color)
                    .frame(height: 26)
            }
        }
    }

    // MARK: - 加练奖励

    private var rewardCard: some View {
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    HStack(spacing: 6) {
                        Text("加练奖励")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)
                        Pill(text: "\(engine.bonusTiersToday)/\(RewardRules.dailyBonusCap)")
                    }
                    Spacer(minLength: 0)
                    Text(engine.bonusUnitDescription)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                HStack(spacing: 6) {
                    ForEach(0..<RewardRules.dailyBonusCap, id: \.self) { index in
                        Circle()
                            .fill(index < engine.bonusTiersToday ? Color.brand : Color.primary.opacity(0.12))
                            .frame(width: 16, height: 16)
                    }
                    Spacer(minLength: 0)
                    Text(engine.bonusNextDescription)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
    }

    // MARK: - 三栏汇总

    private var miniStats: some View {
        Card(padding: 10) {
            HStack(spacing: 0) {
                metric("距离", value: Fmt.km(engine.distanceMeters), unit: "km")
                VLine()
                metric("步数", value: "\(engine.steps)", unit: "")
                VLine()
                metric("消耗", value: "\(Int(engine.calories))", unit: "kcal")
            }
        }
    }

    private func metric(_ label: String, value: String, unit: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Color.textMuted)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.textPrimary)
                    .monospacedDigit()
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 10))
                        .foregroundStyle(Color.textMuted)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 提示

    private var currentTip: String? {
        if engine.locationDenied {
            return "未授权定位，轨迹地图不可用；可在系统设置开启"
        }
        if engine.motionDenied {
            return "未授权“运动与健身”，仅计时中；到系统设置开启后可计步"
        }
        if engine.reachedTarget && engine.bonusTiersToday >= RewardRules.dailyBonusCap {
            return "加练奖励已拿满，注意拉伸休息"
        }
        if engine.elapsed >= Double(RewardRules.dailyMinutesSoftCap) * 60 {
            return "已运动超过 2 小时，记得补水与拉伸"
        }
        if !engine.motionAvailable {
            return "此设备不支持计步，仅计时"
        }
        return nil
    }

    private func tipView(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text("💡")
                .font(.system(size: 12))
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Color.warn)
                .lineLimit(2)
            Spacer(minLength: 0)
            if engine.motionDenied || engine.locationDenied {
                Button("去设置") { openSettings() }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.brand)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.warn.opacity(0.08)))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.warn.opacity(0.18), lineWidth: 1)
        )
    }

    // MARK: - 控制

    private var controls: some View {
        HStack(spacing: 56) {
            VStack(spacing: 6) {
                Button {
                    if engine.isPaused {
                        engine.resume()
                    } else {
                        engine.pause()
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color.brandGradient)
                            .frame(width: 64, height: 64)
                        Image(systemName: engine.isPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(Color.ink)
                    }
                }
                .buttonStyle(.plain)
                Text(engine.isPaused ? "继续" : "暂停")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.textMuted)
            }

            VStack(spacing: 6) {
                HoldToEndButton { handleEnd() }
                Text("长按结束")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.textMuted)
            }
        }
        .padding(.top, 2)
    }

    private func handleEnd() {
        if engine.elapsed < 30 {
            tooShortAlert = true
        } else {
            engine.finish()
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - 长按结束按钮

struct HoldToEndButton: View {
    var onTrigger: () -> Void
    @State private var holding = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.danger.opacity(0.14))
            Circle()
                .strokeBorder(Color.danger.opacity(0.35), lineWidth: 1)
            Circle()
                .trim(from: 0, to: holding ? 1 : 0)
                .stroke(Color.danger, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.8), value: holding)
            Image(systemName: "stop.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.danger)
        }
        .frame(width: 64, height: 64)
        .scaleEffect(holding ? 0.96 : 1)
        .onLongPressGesture(
            minimumDuration: 0.8,
            maximumDistance: 30,
            perform: { onTrigger() },
            onPressingChanged: { isPressing in holding = isPressing }
        )
    }
}
