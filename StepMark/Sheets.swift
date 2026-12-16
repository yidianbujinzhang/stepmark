import SwiftUI

// MARK: - 快速打卡（手动补录）

struct QuickCheckInSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var type: WorkoutType = .jog
    @State private var minutes = 30
    @State private var steps = 3000

    var body: some View {
        NavigationStack {
            Form {
                Section("运动类型") {
                    Picker("类型", selection: $type) {
                        ForEach(WorkoutType.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section("补录数据") {
                    Stepper("时长：\(minutes) 分钟", value: $minutes, in: 5...300, step: 5)
                    Stepper("步数：\(steps) 步", value: $steps, in: 0...50000, step: 500)
                }
                Section {
                    Button("确认打卡") {
                        _ = store.addManualSession(type: type, minutes: minutes, steps: steps)
                        dismiss()
                    }
                    .disabled(store.hasCheckedInToday)
                    if store.hasCheckedInToday {
                        Text("今天已经打过卡了")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("手动补录计入连续打卡，但不发放能量与加练奖励。")
                }
            }
            .navigationTitle("快速打卡")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 每日提醒快捷设置

struct ReminderQuickSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Toggle("每日锻炼提醒", isOn: Binding(
                    get: { store.data.prefs.dailyReminderOn },
                    set: { newValue in
                        store.data.prefs.dailyReminderOn = newValue
                        NotificationScheduler.rebuild(data: store.data)
                    }
                ))
                DatePicker("提醒时间", selection: reminderDateBinding, displayedComponents: .hourAndMinute)
                TextField("提醒文案", text: Binding(
                    get: { store.data.prefs.reminderText },
                    set: { store.data.prefs.reminderText = $0 }
                ))
                .submitLabel(.done)
                .onSubmit {
                    NotificationScheduler.rebuild(data: store.data)
                }
            }
            .navigationTitle("提醒设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var reminderDateBinding: Binding<Date> {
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
                NotificationScheduler.rebuild(data: store.data)
            }
        )
    }
}
