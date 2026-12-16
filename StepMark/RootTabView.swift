import SwiftUI

struct RootTabView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var engine: LiveSessionEngine
    @State private var tab: Tab = .today
    @State private var showLive = false

    enum Tab: Hashable {
        case today, plan, history, settings
    }

    var body: some View {
        TabView(selection: $tab) {
            TodayView(onStart: { plan in start(plan) }, onResume: { showLive = true })
                .tabItem { Label("今日", systemImage: "house.fill") }
                .tag(Tab.today)
            PlanView(onStart: { plan in start(plan) })
                .tabItem { Label("计划", systemImage: "calendar") }
                .tag(Tab.plan)
            HistoryView()
                .tabItem { Label("记录", systemImage: "chart.bar.fill") }
                .tag(Tab.history)
            SettingsView()
                .tabItem { Label("我的", systemImage: "person.fill") }
                .tag(Tab.settings)
        }
        .tint(Color.brand)
        .fullScreenCover(isPresented: $showLive) {
            LiveFlowView()
                .environmentObject(store)
                .environmentObject(engine)
        }
    }

    private func start(_ plan: PlanItem?) {
        // 已有进行中的运动时，直接回到运动页，避免覆盖当前会话
        if engine.isRunning && engine.finishedSession == nil {
            showLive = true
            return
        }
        engine.start(type: plan?.type ?? .jog, plan: plan)
        showLive = true
    }
}
