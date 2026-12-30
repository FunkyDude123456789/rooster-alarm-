import SwiftUI

/// The screen that covers everything until the objectives are done.
struct RingView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var sound = SoundPlayer.shared
    let session: RingSession
    /// Goes up every second, so the volume is checked again.
    @State private var beat = 0
    @State private var askSwap = false
    @State private var clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.isTest ? "Test ring" : session.title).font(.headline)
                    Text("Ringing since \(session.firedAt.formatted(date: .omitted, time: .shortened))")
                        .font(.subheadline).foregroundStyle(Theme.soft)
                }
                Spacer()
                if session.steps.count > 1 {
                    Text("\(session.index + 1) of \(session.steps.count)").font(.headline.monospacedDigit())
                }
            }
            if session.steps.count > 1 {
                ProgressView(value: Double(session.index), total: Double(session.steps.count)).tint(Theme.accent)
            }
            if let step = session.current {
                MissionView(step: step, preview: false) { store.finishStep() }
                    .id("\(session.key)-\(session.index)-\(session.swaps)")
                if step.kind != .math {
                    Button("I can't do this one") { askSwap = true }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft).padding(.bottom, 4)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.dawn.ignoresSafeArea())
        .background {
            if store.data.settings.keepVolumeUp { VolumeKeeper(tick: beat).frame(width: 1, height: 1) }
        }
        .confirmationDialog("Swap it for 10 hard math problems?", isPresented: $askSwap, titleVisibility: .visible) {
            Button("Give me the math") { store.swapStep() }
            Button("Keep trying", role: .cancel) {}
        } message: {
            Text("The alarm keeps ringing until they are solved.")
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            keepSounding()
            store.heartbeat()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            sound.stop()
        }
        .onChange(of: session.index) { _, _ in keepSounding() }
        .onChange(of: session.swaps) { _, _ in keepSounding() }
        .onReceive(clock) { _ in
            beat += 1
            keepSounding()
            // Only push the backups ahead while this screen is really making noise.
            guard sound.audible else { return }
            store.takeOver()
            if Date().timeIntervalSince(session.chainBase) > 20 { store.heartbeat() }
        }
    }

    /// Runs every second. Whatever stopped the sound (a call, another screen, a failed start), this brings it back.
    private func keepSounding() {
        guard !Demo.on else { return }
        // Dancing brings its own music, once a track is picked.
        if session.current?.kind == .dance, let now = sound.playing, DanceTrack.all.contains(where: { $0.file == now }) {
            sound.nudge()
        } else {
            sound.play(AlarmSound.named(session.soundID).file, buzzing: true)
        }
    }
}

struct FollowUpView: View {
    @EnvironmentObject var store: Store
    @State private var held = 0.0
    @State private var holding = false
    @State private var clock = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("👀").font(.system(size: 90))
            Text("Still up?").font(.largeTitle.bold())
            Text("Hold the button for 3 seconds. If you don't, it rings again.")
                .multilineTextAlignment(.center).foregroundStyle(Theme.soft)
            Spacer()
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 20).fill(Theme.ink.opacity(0.25))
                GeometryReader { g in RoundedRectangle(cornerRadius: 20).fill(Theme.ink).frame(width: g.size.width * held / 3) }
                Text(holding ? "Keep holding" : "Hold: I'm up").font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity)
            }
            .frame(height: 64)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in holding = true }.onEnded { _ in holding = false; held = 0 })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("I'm up")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { store.confirmUp() }
        }
        .padding(24)
        .background(Theme.dawn.ignoresSafeArea())
        .onDisappear { SoundPlayer.shared.stop() }
        .onReceive(clock) { _ in
            if !Demo.on, let f = store.data.followUp {
                SoundPlayer.shared.play(AlarmSound.named(f.soundID).file, buzzing: true)
                if SoundPlayer.shared.audible { store.takeOver() }
            }
            guard holding else { return }
            held = min(3, held + 0.05)
            if held >= 3 { holding = false; store.confirmUp() }
        }
    }
}

struct WinView: View {
    @EnvironmentObject var store: Store
    let win: Win
    @State private var page = 0

    private var awards: [Award] { win.awards.compactMap { id in Award.all.first { $0.id == id } } }

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            if page == 0 {
                Text(win.isTest ? "✅" : "🌅").font(.system(size: 110))
                Text(win.isTest ? "The test worked" : "You're up!").font(.largeTitle.bold())
                Text(win.isTest ? "This one doesn't count toward your streak."
                                : "It took you \(Stats.length(seconds: win.took)).").foregroundStyle(Theme.soft)
                if !win.isTest {
                    Label("\(win.streak) in a row", systemImage: "flame.fill").font(.title2.bold()).foregroundStyle(Theme.accent)
                }
            } else {
                let a = awards[page - 1]
                Text("Award won!").font(.largeTitle.bold())
                Medal(award: a, won: true, size: 210)
                Text(a.title).font(.title2.bold())
                Text(a.detail).foregroundStyle(Theme.soft)
            }
            Spacer()
            HStack {
                if page > 0 {
                    ShareLink(item: "I won “\(awards[page - 1].title)” for getting out of bed.") {
                        Image(systemName: "square.and.arrow.up").font(.title3.bold()).foregroundStyle(Theme.ink)
                            .frame(width: 56, height: 56).background(.white, in: RoundedRectangle(cornerRadius: 18))
                    }.accessibilityLabel("Share")
                }
                Button(page < awards.count ? "Next" : "Start the day") {
                    if page < awards.count { page += 1 } else { store.win = nil }
                }.buttonStyle(BigButton())
            }
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [Color(hex: 0xFFE3A8), .white, Color(hex: 0xFFD98A)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }
}
