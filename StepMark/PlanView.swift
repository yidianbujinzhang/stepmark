import SwiftUI

struct PlanView: View {
    @EnvironmentObject var store: AppStore
    var onStart: (PlanItem) -> Void

    @State private var showNew = false
    @State private var editingPlan: PlanItem?

    // MARK: - 本周

    private var weekDays: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let iso = Fmt.isoWeekday(today)
        let monday = cal.date(byAdding: .day, value: -(iso - 1), to: today) ?? today
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }

    private var weekRangeText: String {
        guard let first = weekDays.first, let last = weekDays.last else { return "" }
        return "\(Fmt.shortDay(first)) – \(Fmt.shortDay(last))"
    }

    // MARK: - 视图

    var body: some View {
        ZStack {
            Color.appBg.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    ScreenHeader("锻炼计划", eyebrow: weekRangeText) {
                        Button {
                            showNew = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text("新建")
                            }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.ink)
                            .padding(.horizontal, 12)
                            .frame(height: 34)
                            .background(Capsule().fill(Color.brandGradient))
                        }
                        .buttonStyle(.plain)
                    }

                    weekStrip

                    if store.data.plans.isEmpty {
                        emptyCard
                    } else {
                        sectionRow
                        ForEach($store.data.plans) { $plan in
                            planCard($plan)
                        }
                        rateCard
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
        .sheet(isPresented: $showNew) {
            PlanEditorView(editing: nil).environmentObject(store)
        }
        .sheet(item: $editingPlan) { plan in
            PlanEditorView(editing: plan).environmentObject(store)
        }
    }

    private var sectionRow: some View {
        HStack {
            Text("每周计划")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
            Spacer()
            Text("共 \(store.data.plans.count) 项")
                .font(.system(size: 12))
                .foregroundStyle(Color.brand)
        }
        .padding(.top, 2)
    }

    // MARK: - 周日历条

    private var weekStrip: some View {
        Card(padding: 8) {
            HStack(spacing: 0) {
                ForEach(weekDays.indices, id: \.self) { index in
                    weekCell(day: weekDays[index], index: index)
                }
            }
        }
    }

    private func weekCell(day: Date, index: Int) -> some View {
        let cal = Calendar.current
        let isToday = cal.isDateInToday(day)
        let done = store.data.checkIns.contains { cal.isDate($0.day, inSameDayAs: day) }
        let planned = store.data.plans.contains { $0.isEnabled && $0.occurs(on: day) }

        return VStack(spacing: 2) {
            Text(Fmt.weekdayNames[index])
                .font(.system(size: 10))
                .foregroundStyle(Color.textMuted)
            Text("\(cal.component(.day, from: day))")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.textPrimary)
                .monospacedDigit()
            Group {
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.brand)
                } else if planned {
                    Circle()
                        .fill(Color.brand2)
                        .frame(width: 5, height: 5)
                } else {
                    Color.clear.frame(width: 5, height: 5)
                }
            }
            .frame(height: 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isToday ? Color.brand.opacity(0.12) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isToday ? Color.brand.opacity(0.35) : Color.clear, lineWidth: 1)
        )
    }

    // MARK: - 计划卡

    private func planCard(_ plan: Binding<PlanItem>) -> some View {
        let p = plan.wrappedValue
        return Card(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text(p.type.emoji)
                        .font(.system(size: 17))
                        .frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.brand.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.type.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)
                        Text(planScheduleText(p))
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                    Toggle("", isOn: Binding(
                        get: { p.isEnabled },
                        set: { newValue in
                            plan.wrappedValue.isEnabled = newValue
                            NotificationScheduler.rebuild(data: store.data)
                        }
                    ))
                    .labelsHidden()
                    .tint(Color.brand)
                }
                HStack(spacing: 6) {
                    Pill(text: "目标 \(p.target.displayLabel)", tint: .textMuted, filled: false)
                    Pill(text: "达标自动打卡")
                    Spacer(minLength: 0)
                    Button("编辑") {
                        editingPlan = plan.wrappedValue
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.textMuted)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            editingPlan = plan.wrappedValue
        }
    }

    private func planScheduleText(_ p: PlanItem) -> String {
        var text: String
        if let one = p.oneOffDate {
            text = "仅一次 · \(Fmt.monthDay(one))"
        } else if !p.weekdays.isEmpty {
            let names = p.weekdays.sorted().map { Fmt.weekdayNames[max(0, min(6, $0 - 1))] }.joined(separator: "、")
            text = "每周\(names)"
        } else {
            text = "未设置重复"
        }
        if p.remindOn {
            text += " · \(Fmt.hm(p.remindHour, p.remindMinute)) 提醒"
        }
        return text
    }

    // MARK: - 完成率

    private var rateCard: some View {
        let stats = store.monthlyPlanStats()
        let pct = stats.total > 0 ? Double(stats.done) / Double(stats.total) : 0
        return Card(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("本月按计划完成率")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.textMuted)
                    Spacer()
                    Text("\(Int((pct * 100).rounded()))%")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                        .monospacedDigit()
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.10))
                        Capsule()
                            .fill(Color.brandGradient)
                            .frame(width: max(8, geo.size.width * CGFloat(min(1, pct))))
                    }
                }
                .frame(height: 8)
            }
        }
    }

    // MARK: - 空状态

    private var emptyCard: some View {
        Card(padding: 18) {
            VStack(spacing: 10) {
                Text("🏃")
                    .font(.system(size: 34))
                Text("还没有计划")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
                Text("定好哪天练、练多少，到点提醒你；达到目标自动打卡。")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.textMuted)
                    .multilineTextAlignment(.center)
                Button("新建计划") { showNew = true }
                    .buttonStyle(PrimaryButtonStyle())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }
}
