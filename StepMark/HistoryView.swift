import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var store: AppStore

    @State private var month: Date = Date()
    @State private var filter: WorkoutType?
    @State private var detailSession: WorkoutSession?

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var sessions: [WorkoutSession] {
        store.data.sessions
            .filter { filter == nil || $0.type == filter }
            .sorted { $0.start > $1.start }
    }

    private var monthCheckInCount: Int {
        let cal = Calendar.current
        return store.data.checkIns.filter {
            cal.isDate($0.day, equalTo: month, toGranularity: .month)
        }.count
    }

    private var totalDistance: Double {
        store.data.sessions.reduce(0) { $0 + $1.distanceMeters }
    }

    /// 以周一开头的月历格（1 号为周一则没有前置空格）
    private var monthDays: [Date?] {
        let cal = Calendar.current
        guard let interval = cal.dateInterval(of: .month, for: month) else { return [] }
        let first = interval.start
        let leading = Fmt.isoWeekday(first) - 1
        let daysInMonth = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        var cells: [Date?] = Array(repeating: nil, count: leading)
        for d in 0..<daysInMonth {
            if let date = cal.date(byAdding: .day, value: d, to: first) {
                cells.append(date)
            }
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }

    // MARK: - 视图

    var body: some View {
        ZStack {
            Color.appBg.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    ScreenHeader("锻炼记录", eyebrow: Fmt.monthTitle(month)) {
                        filterMenu
                    }
                    summaryCard
                    calendarCard
                    recentSection
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
        .sheet(item: $detailSession) { session in
            SessionDetailView(session: session).environmentObject(store)
        }
    }

    private var filterMenu: some View {
        Menu {
            Button("全部") { filter = nil }
            ForEach(WorkoutType.allCases) { item in
                Button(item.title) { filter = item }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.surface))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.hairline, lineWidth: 1)
                )
        }
    }

    private var summaryCard: some View {
        Card(padding: 12) {
            HStack(spacing: 0) {
                summaryColumn(value: "\(monthCheckInCount)", unit: "天", label: "本月打卡")
                VLine(height: 34)
                summaryColumn(value: "\(store.data.streakDays)", unit: "天", label: "连续打卡")
                VLine(height: 34)
                summaryColumn(value: Fmt.km(totalDistance, decimals: 1), unit: "km", label: "累计里程")
            }
        }
    }

    private func summaryColumn(value: String, unit: String, label: String) -> some View {
        VStack(spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.textPrimary)
                    .monospacedDigit()
                Text(unit)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.textMuted)
            }
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(Color.textMuted)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 月历热图

    private var calendarCard: some View {
        Card(padding: 12) {
            VStack(spacing: 6) {
                HStack {
                    Button { shiftMonth(-1) } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.textMuted)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text(Fmt.monthTitle(month))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                    Spacer()
                    Button { shiftMonth(1) } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.textMuted)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                }
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(Fmt.weekdayNames, id: \.self) { name in
                        Text(name)
                            .font(.system(size: 10))
                            .foregroundStyle(Color.textMuted)
                            .frame(maxWidth: .infinity)
                    }
                    ForEach(monthDays.indices, id: \.self) { index in
                        dayCell(monthDays[index])
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func dayCell(_ day: Date?) -> some View {
        if let day {
            let cal = Calendar.current
            let minutes = store.data.sessions
                .filter { cal.isDate($0.start, inSameDayAs: day) }
                .reduce(0.0) { $0 + $1.duration } / 60
            let level = intensityLevel(minutes)
            let isToday = cal.isDateInToday(day)
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(intensityColor(level))
                if isToday {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.brand, lineWidth: 1.5)
                }
                Text("\(cal.component(.day, from: day))")
                    .font(.system(size: 12, weight: isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Color.brand : Color.textPrimary)
                    .monospacedDigit()
            }
            .frame(height: 26)
        } else {
            Color.clear.frame(height: 26)
        }
    }

    private func intensityLevel(_ minutes: Double) -> Int {
        if minutes <= 0 { return 0 }
        if minutes < 15 { return 1 }
        if minutes < 30 { return 2 }
        if minutes < 45 { return 3 }
        return 4
    }

    private func intensityColor(_ level: Int) -> Color {
        switch level {
        case 0: return Color.primary.opacity(0.04)
        case 1: return Color.brand.opacity(0.14)
        case 2: return Color.brand.opacity(0.24)
        case 3: return Color.brand.opacity(0.36)
        default: return Color.brand.opacity(0.55)
        }
    }

    private func shiftMonth(_ value: Int) {
        if let newMonth = Calendar.current.date(byAdding: .month, value: value, to: month) {
            month = newMonth
        }
    }

    // MARK: - 最近记录

    @ViewBuilder
    private var recentSection: some View {
        HStack {
            Text("最近记录")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
            Spacer()
            Text("\(sessions.count) 条")
                .font(.system(size: 12))
                .foregroundStyle(Color.textMuted)
        }
        .padding(.top, 2)

        if sessions.isEmpty {
            Card(padding: 18) {
                VStack(spacing: 6) {
                    Text("还没有记录")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                    Text("完成一次运动并达到目标，就会自动出现在这里。")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.textMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            ForEach(sessions) { session in
                Button {
                    detailSession = session
                } label: {
                    historyRow(session)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func historyRow(_ s: WorkoutSession) -> some View {
        let cal = Calendar.current
        return HStack(spacing: 10) {
            VStack(spacing: 1) {
                Text("\(cal.component(.day, from: s.start))")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.textPrimary)
                    .monospacedDigit()
                Text(Fmt.weekdayShortCN(s.start))
                    .font(.system(size: 9))
                    .foregroundStyle(Color.textMuted)
            }
            .frame(width: 38, height: 38)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.surface2))

            Text(s.type.emoji)
                .font(.system(size: 17))
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.brand.opacity(0.14)))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("\(s.type.title) · \(Fmt.minutesShort(s.duration))")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                    if s.autoCheckedIn {
                        Pill(text: "自动")
                    } else if s.checkInKind == .manual {
                        Pill(text: "手动", tint: .textMuted)
                    }
                }
                Text("\(Fmt.km(s.distanceMeters)) km · 步幅 \(Int(s.avgStrideCm.rounded())) cm · 步频 \(Int(s.avgCadence.rounded()))")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
            TrackThumbnailView(track: s.track, size: 48)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.textMuted)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.surface))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.hairline, lineWidth: 1)
        )
    }
}

// MARK: - 记录详情

struct SessionDetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let session: WorkoutSession

    @State private var confirmDelete = false
    @State private var showShare = false

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var hasChartData: Bool {
        session.samples.contains { $0.strideCm != nil || $0.cadence != nil }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.appBg.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            Text(session.type.emoji)
                                .font(.system(size: 22))
                                .frame(width: 44, height: 44)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.brand.opacity(0.14)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(session.type.title) · \(Fmt.durationCN(session.duration))")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Color.textPrimary)
                                Text(Fmt.monthDay(session.start))
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.textMuted)
                            }
                            Spacer()
                            if session.autoCheckedIn {
                                Pill(text: "已自动打卡")
                            }
                        }

                        TrackMapCard(track: session.track, height: 200)

                        LazyVGrid(columns: columns, spacing: 10) {
                            MetricCard(title: "步数", value: "\(session.steps)")
                            MetricCard(title: "距离", value: Fmt.km(session.distanceMeters), unit: "km")
                            MetricCard(title: "平均步幅", value: String(format: "%.0f", session.avgStrideCm), unit: "cm")
                            MetricCard(title: "平均步频", value: String(format: "%.0f", session.avgCadence), unit: "步/分")
                            MetricCard(title: "消耗", value: "\(Int(session.calories))", unit: "kcal")
                            MetricCard(title: "加练奖励", value: "+\(session.bonusEnergy)", unit: "能量")
                        }

                        Button {
                            showShare = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 13, weight: .bold))
                                Text("生成分享图")
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())

                        if hasChartData {
                            chartCard(
                                title: "步幅 (cm)",
                                values: session.samples.compactMap { $0.strideCm },
                                color: .brand
                            )
                            chartCard(
                                title: "步频 (步/分)",
                                values: session.samples.compactMap { $0.cadence },
                                color: .brand2
                            )
                        }

                        if !session.unlockedBadges.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: "medal.fill").foregroundStyle(Color.warn)
                                Text("解锁徽章").font(.system(size: 12)).foregroundStyle(Color.textMuted)
                                ForEach(session.unlockedBadges, id: \.self) { raw in
                                    if let badge = BadgeID(rawValue: raw) {
                                        Pill(text: badge.title, tint: .warn)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle("运动详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
            .alert("删除这条记录？", isPresented: $confirmDelete) {
                Button("删除", role: .destructive) {
                    store.deleteSession(session.id)
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后无法恢复")
            }
            .sheet(isPresented: $showShare) {
                ShareCardSheet(session: session)
            }
        }
    }

    private func chartCard(title: String, values: [Double], color: Color) -> some View {
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.textMuted)
                Sparkline(values: values, color: color)
                    .frame(height: 70)
            }
        }
    }
}
