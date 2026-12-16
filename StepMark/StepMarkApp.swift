import SwiftUI
import UIKit

@main
struct StepMarkApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store: AppStore
    @StateObject private var engine: LiveSessionEngine

    init() {
        let store = AppStore()
        _store = StateObject(wrappedValue: store)
        _engine = StateObject(wrappedValue: LiveSessionEngine(store: store))

        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.043, green: 0.059, blue: 0.078, alpha: 1)
                : UIColor(red: 0.949, green: 0.961, blue: 0.980, alpha: 1)
        }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(store)
                .environmentObject(engine)
                .onAppear {
                    NotificationScheduler.rebuild(data: store.data)
                    SigningClock.syncReminder(enabled: store.data.prefs.signingReminderOn)
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        // 回到前台时同步一次签名到期提醒（已授权才会挂）
                        SigningClock.syncReminder(enabled: store.data.prefs.signingReminderOn)
                    }
                }
        }
    }
}
