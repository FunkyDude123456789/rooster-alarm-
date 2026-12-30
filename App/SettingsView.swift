import AVFoundation
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            Form {
                Section("Ringing") {
                    LabeledContent("Alarms allowed", value: store.allowed ? "Yes" : "No")
                    if !store.allowed {
                        Button("Allow alarms") {
                            Task { if await !store.askPermission(), let u = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(u) } }
                        }
                    }
                    Toggle("Turn the volume back up", isOn: Binding(get: { store.data.settings.keepVolumeUp }, set: { v in store.change { $0.settings.keepVolumeUp = v } }))
                }
                Section { Text("Test every new alarm with “Ring in 15 seconds”, with the phone locked. Until this app has woken you a few times, keep a second alarm.") } header: { Text("Before you trust it") }
                Section { Text("If you install this app from a computer with a free Apple ID, it stops opening after 7 days. Renew it before then, or your alarm won't lead anywhere.") } header: { Text("Every week") }
                Section { Text("Photos and videos are checked on this phone and never saved or sent. The one exception is your made bed photo, which stays on this phone.") } header: { Text("Privacy") }
            }.navigationTitle("Settings")
        }
    }
}

struct OnboardingView: View {
    @EnvironmentObject var store: Store
    @State private var refused = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            Text("🐓").font(.system(size: 90))
            Text("Rooster only stops when you're up.").font(.largeTitle.bold())
            Text("Pick what you have to do each morning: push-ups, math, a photo of the sky. Finish it and the ringing ends. Tap Stop without doing it and it rings again.")
                .foregroundStyle(Theme.soft)
            if refused { Text("Without permission nothing can ring. You can allow it later in Settings.").foregroundStyle(Theme.accent) }
            Spacer()
            Button("Continue") {
                Task {
                    let ok = await store.askPermission()
                    _ = await AVCaptureDevice.requestAccess(for: .video)
                    if ok || refused { store.change { $0.settings.onboarded = true } } else { refused = true }
                }
            }.buttonStyle(BigButton(color: Theme.accent))
        }.padding(26).background(Theme.dawn.ignoresSafeArea())
    }
}
