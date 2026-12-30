import SwiftUI

@main
struct RoosterApp: App {
    @StateObject private var store = Store.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.light)
                .tint(Theme.accent)
                .task { await store.start() }
                .onChange(of: phase) { _, now in
                    if now == .active { store.wake() }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var tab = Demo.tab
    @State private var clock = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            if !store.data.settings.onboarded {
                OnboardingView()
            } else {
                TabView(selection: $tab) {
                    HomeView(openAlarms: { tab = 1 }).tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
                    AlarmsView().tabItem { Label("Alarms", systemImage: "alarm.fill") }.tag(1)
                    AnalyticsView().tabItem { Label("Analytics", systemImage: "chart.bar.fill") }.tag(2)
                    SettingsView().tabItem { Label("Settings", systemImage: "gearshape.fill") }.tag(3)
                }
            }
            // These cover everything. Open sheets close themselves when store.mustShow turns true.
            if let s = store.data.session {
                RingView(session: s).transition(.opacity).zIndex(3)
            } else if let win = store.win {
                WinView(win: win).transition(.opacity).zIndex(2)
            } else if store.followUpDue {
                FollowUpView().transition(.opacity).zIndex(2)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: store.data.session == nil)
        .onReceive(clock) { _ in store.tick() }
    }
}
