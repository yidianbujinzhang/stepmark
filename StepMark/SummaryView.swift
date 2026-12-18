import SwiftUI

struct SummaryView: View {
    @EnvironmentObject var store: AppStore
    let session: WorkoutSession
    var onDone: () -> Void
    @State private var showShare = false
    @State private var showRelax = false

    private var subtitle: String {
        var text = "\(session.type.title) · \(Fmt.durationCN(session.duration))"
        if session.autoCheckedIn {
            text += " · 已自动打卡"
        } else if session.checkInKind == .manual {
            text += " · 已手动打卡"
        } else {
            text += " · 未达标"
        }
        return text
    }

    private var previousSession: WorkoutSession? {
        let sorted = store.data.sessions.sorted { $0.start < $1.start }
        guard let idx = sorted.firstIndex(where: { $0.id == session.id }), idx > 0 else { return nil }
        return sorted[idx - 1]
    }

    private var compareText: String? {
        guard let prev = previousSession else { return nil }
        let delta = session.distanceMeters - prev.distanceMeters
        if abs(delta) < 1 { return "跟上次距离差不多" }
        let meters = Int(abs(delta).rounded())
        return delta > 0 ? "比上次多跑了 \(meters) m" : "比上次少跑了 \(meters) m"
    }

    private var shareText: String {
        "我用步迹完成了\(session.type.title) \(Fmt.durationCN(session.duration))，\(Fmt.km(session.distanceMeters)) km，\(session.steps) 步。"
    }

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    }

    var body: some View {
        ZStack {
            Color.appBg.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    HStack {
                        Text(Fmt.monthDay(session.start))
                            .font(.system(size: 12))
                            .foregroundStyle(Color.textMuted)
                        Spacer()
                        IconButton(systemName: "xmark") { onDone() }
                    }

                    checkCircle

                    VStack(spacing: 4) {
                        Text(session.autoCheckedIn ? "打卡成功！" : "锻炼完成")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Color.textPrimary)
                        Text(subtitle)
                            .font(.system(size: 13))
                            .foregroundStyle(Color.textMuted)
                    }

                    resultGrid

                    if let cmp = compareText {
                        compareRow(cmp)
                    }

                    if session.autoCheckedIn || session.bonusEnergy > 0 {
                        rewardCard
                    }

                    if !session.unlockedBadges.isEmpty {
                        badgeRow
                    }

                    RelaxEntryCard(subtitle: "图文讲解 · 拉伸放松一下") { showRelax = true }

                    HStack(spacing: 10) {
                        Button {
                            showShare = true
                        } label: {
                            Text("分享")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color.textPrimary)
                                .frame(width: 104, height: 52)
                                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.surface))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .strokeBorder(Color.hairline, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        Button("完成") { onDone() }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
        }
        .sheet(isPresented: $showShare) {
            ShareCardSheet(session: session)
        }
        .sheet(isPresented: $showRelax) {
            RelaxHomeView()
        }
    }

    private var checkCircle: some View {
        ZStack {
            Circle()
                .stroke(Color.brand.opacity(0.16), lineWidth: 6)
            Circle()
                .trim(from: 0, to: 1)
                .stroke(Color.brandGradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "checkmark")
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(Color.brand)
        }
        .frame(width: 104, height: 104)
        .padding(.top, 2)
    }

    private var resultGrid: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            MetricCard(title: "总时长", value: Fmt.elapsed(session.duration))
            MetricCard(title: "步数", value: "\(session.steps)")
            MetricCard(title: "距离", value: Fmt.km(session.distanceMeters), unit: "km")
            MetricCard(title: "平均步幅", value: String(format: "%.0f", session.avgStrideCm), unit: "cm")
            MetricCard(title: "平均步频", value: String(format: "%.0f", session.avgCadence), unit: "步/分")
            MetricCard(title: "消耗", value: "\(Int(session.calories))", unit: "kcal")
        }
    }

    private func compareRow(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.up.right")
                .font(.system(size: 10, weight: .bold))
            Text(text)
                .font(.system(size: 12))
                .fontWeight(.semibold)
        }
        .foregroundStyle(Color.brand)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.brand.opacity(0.08)))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.brand.opacity(0.16), lineWidth: 1)
        )
    }

    private var rewardCard: some View {
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("本次奖励")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                    Spacer()
                    Pill(text: session.autoCheckedIn ? "自动打卡" : "加练")
                }
                HStack(spacing: 6) {
                    ForEach(0..<RewardRules.dailyBonusCap, id: \.self) { index in
                        Circle()
                            .fill(index < session.bonusTiersEarned ? Color.brand : Color.primary.opacity(0.12))
                            .frame(width: 16, height: 16)
                    }
                    Spacer(minLength: 0)
                    Text("基础 +\(session.autoCheckedIn ? RewardRules.baseAutoEnergy : 0) · 加练 +\(session.bonusEnergy) = +\(session.bonusEnergy + (session.autoCheckedIn ? RewardRules.baseAutoEnergy : 0)) 能量")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
    }

    private var badgeRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "medal.fill")
                .foregroundStyle(Color.warn)
            Text("解锁徽章")
                .font(.system(size: 12))
                .foregroundStyle(Color.textMuted)
            ForEach(session.unlockedBadges, id: \.self) { raw in
                if let badge = BadgeID(rawValue: raw) {
                    Pill(text: badge.title, tint: .warn)
                }
            }
            Spacer(minLength: 0)
        }
    }
}
