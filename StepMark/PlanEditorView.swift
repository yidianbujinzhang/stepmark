import SwiftUI

struct PlanEditorView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let editing: PlanItem?

    @State private var type: WorkoutType
    @State private var targetKind: TargetKind
    @State private var targetAmount: Double
    @State private var weekdays: Set<Int>
    @State private var isOneOff: Bool
    @State private var oneOffDate: Date
    @State private var remindOn: Bool
    @State private var remindHour: Int
    @State private var remindMinute: Int
    @State private var showDeleteDialog = false
    @State private var errorMessage: String?

    init(editing: PlanItem?) {
        self.editing = editing
        _type = State(initialValue: editing?.type ?? .jog)
        _targetKind = State(initialValue: editing?.target.kind ?? .duration)
        switch editing?.target {
        case .duration(let m)?:
            _targetAmount = State(initialValue: Double(m))
        case .steps(let s)?:
            _targetAmount = State(initialValue: Double(s))
        case .distance(let km)?:
            _targetAmount = State(initialValue: km)
        default:
            _targetAmount = State(initialValue: 30)
        }
        _weekdays = State(initialValue: editing?.weekdays ?? [1, 3, 5])
        _isOneOff = State(initialValue: editing?.oneOffDate != nil)
        _oneOffDate = State(initialValue: editing?.oneOffDate ?? Date())
        _remindOn = State(initialValue: editing?.remindOn ?? true)
        _remindHour = State(initialValue: editing?.remindHour ?? 19)
        _remindMinute = State(initialValue: editing?.remindMinute ?? 0)
    }

    // MARK: - 目标文案

    private var targetText: String {
        switch targetKind {
        case .duration: return "\(Int(targetAmount)) 分钟"
        case .steps: return "\(Int(targetAmount).formatted()) 步"
        case .distance: return String(format: "%.1f km", targetAmount)
        }
    }

    private var newTarget: PlanTarget {
        switch targetKind {
        case .duration: return .duration(minutes: max(1, Int(targetAmount)))
        case .steps: return .steps(max(100, Int(targetAmount)))
        case .distance: return .distance(km: max(0.1, targetAmount))
        }
    }

    private var remindDateBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(
                    bySettingHour: remindHour,
                    minute: remindMinute,
                    second: 0,
                    of: Date()
                ) ?? Date()
            },
            set: { newValue in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                remindHour = comps.hour ?? 19
                remindMinute = comps.minute ?? 0
            }
        )
    }

    // MARK: - 视图

    var body: some View {
        NavigationStack {
            ZStack {
                Color.appBg.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        sectionTitle("运动类型")
                        typeSection
                        sectionTitle("目标")
                        targetSection
                        sectionTitle("重复")
                        repeatSection
                        sectionTitle("提醒")
                        remindSection
                        Text("达到目标自动打卡 · 继续练可得加练奖励")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                        Button(editing == nil ? "保存计划" : "保存修改") {
                            save()
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        if editing != nil {
                            Button(role: .destructive) {
                                showDeleteDialog = true
                            } label: {
                                Text("删除计划")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.danger)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle(editing == nil ? "新建计划" : "编辑计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
            .confirmationDialog("删除这个计划？", isPresented: $showDeleteDialog, titleVisibility: .visible) {
                Button("删除", role: .destructive) { deletePlan() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后不再提醒")
            }
            .alert(
                "无法保存",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        HStack {
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.textMuted)
            Spacer()
        }
    }

    private var typeSection: some View {
        HStack(spacing: 8) {
            ForEach(WorkoutType.allCases) { item in
                Button {
                    type = item
                } label: {
                    VStack(spacing: 5) {
                        Text(item.emoji).font(.system(size: 18))
                        Text(item.title).font(.system(size: 11))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundStyle(type == item ? Color.textPrimary : Color.textMuted)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(type == item ? Color.brand.opacity(0.10) : Color.surface2)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(type == item ? Color.brand.opacity(0.5) : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var targetSection: some View {
        VStack(spacing: 10) {
            Picker("目标", selection: $targetKind) {
                Text("时长").tag(TargetKind.duration)
                Text("步数").tag(TargetKind.steps)
                Text("距离").tag(TargetKind.distance)
            }
            .pickerStyle(.segmented)
            .onChange(of: targetKind) { _ in
                targetChanged()
            }

            Card(padding: 10) {
                HStack {
                    Button {
                        adjustTarget(-1)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.textPrimary)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.surface2))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text(targetText)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                        .monospacedDigit()
                    Spacer()
                    Button {
                        adjustTarget(1)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.textPrimary)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.surface2))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var repeatSection: some View {
        VStack(spacing: 10) {
            Card(padding: 12) {
                Toggle(isOn: $isOneOff) {
                    Text("仅一次")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.textPrimary)
                }
                .tint(Color.brand)
            }
            if isOneOff {
                Card(padding: 12) {
                    DatePicker("日期", selection: $oneOffDate, displayedComponents: .date)
                        .font(.system(size: 13))
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(1...7, id: \.self) { day in
                        Button {
                            toggleWeekday(day)
                        } label: {
                            Text(Fmt.weekdayNames[max(0, min(6, day - 1))])
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 34, height: 34)
                                .foregroundStyle(weekdays.contains(day) ? Color.ink : Color.textMuted)
                                .background(Circle().fill(weekdays.contains(day) ? Color.brand : Color.surface2))
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var remindSection: some View {
        Card(padding: 12) {
            VStack(spacing: 10) {
                Toggle(isOn: $remindOn) {
                    Text("提醒我")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.textPrimary)
                }
                .tint(Color.brand)
                if remindOn {
                    DatePicker("时间", selection: remindDateBinding, displayedComponents: .hourAndMinute)
                        .font(.system(size: 13))
                }
            }
        }
    }

    // MARK: - 操作

    private func adjustTarget(_ direction: Int) {
        let step: Double
        let range: ClosedRange<Double>
        switch targetKind {
        case .duration:
            step = 5
            range = 5...300
        case .steps:
            step = 500
            range = 500...100_000
        case .distance:
            step = 0.5
            range = 0.5...100
        }
        targetAmount = min(max(targetAmount + Double(direction) * step, range.lowerBound), range.upperBound)
    }

    private func targetChanged() {
        switch targetKind {
        case .duration: targetAmount = 30
        case .steps: targetAmount = 6000
        case .distance: targetAmount = 3
        }
    }

    private func toggleWeekday(_ day: Int) {
        if weekdays.contains(day) {
            weekdays.remove(day)
        } else {
            weekdays.insert(day)
        }
    }

    private func save() {
        if !isOneOff && weekdays.isEmpty {
            errorMessage = "请至少选择一个重复的星期，或开启「仅一次」"
            return
        }
        var plan = editing ?? PlanItem()
        plan.type = type
        plan.target = newTarget
        plan.weekdays = isOneOff ? [] : weekdays
        plan.oneOffDate = isOneOff ? Calendar.current.startOfDay(for: oneOffDate) : nil
        plan.remindOn = remindOn
        plan.remindHour = remindHour
        plan.remindMinute = remindMinute

        if let editing {
            if let index = store.data.plans.firstIndex(where: { $0.id == editing.id }) {
                store.data.plans[index] = plan
            } else {
                store.data.plans.append(plan)
            }
        } else {
            store.data.plans.append(plan)
        }
        NotificationScheduler.rebuild(data: store.data)
        dismiss()
    }

    private func deletePlan() {
        guard let editing else { return }
        store.data.plans.removeAll { $0.id == editing.id }
        NotificationScheduler.rebuild(data: store.data)
        dismiss()
    }
}
