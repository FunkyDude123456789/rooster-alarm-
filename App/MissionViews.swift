import CoreMotion
import SwiftUI

/// Shows one objective. The same view is used for the alarm and for "Try it".
struct MissionView: View {
    let step: ObjectiveStep
    let preview: Bool
    let done: () -> Void
    @State private var finished = false

    private func finish() {
        guard !finished else { return }
        finished = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        done()
    }

    var body: some View {
        Group {
            switch step.kind {
            case .math: MathMission(step: step, done: finish)
            case .phrase: PhraseMission(target: Phrase.target(step.phrase), done: finish)
            case .mole: MoleMission(need: step.amount, done: finish)
            case .bed: PhotoMission(targets: [.bed], done: finish)
            case .sky: PhotoMission(targets: [.sky], done: finish)
            case .grass: PhotoMission(targets: [.grass], done: finish)
            case .toilet: PhotoMission(targets: [.toilet], done: finish)
            case .hunt: PhotoMission(targets: Eyes.huntable.shuffled().prefix(max(1, step.amount)).map { PhotoTarget.thing($0) }, done: finish)
            case .pushUps, .squats, .jumpingJacks: ExerciseMission(kind: step.kind, need: step.amount, done: finish)
            case .dance: DanceMission(seconds: Double(step.amount), done: finish)
            case .steps: StepsMission(need: step.amount, done: finish)
            case .barcode: BarcodeMission(code: step.barcode, done: finish)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: Mental

struct MathMission: View {
    let step: ObjectiveStep
    let done: () -> Void
    @State private var problem: MathProblem
    @State private var solved = 0
    @State private var typed = ""
    @State private var wrong = false

    init(step: ObjectiveStep, done: @escaping () -> Void) {
        self.step = step
        self.done = done
        var rng = SystemRandomNumberGenerator()
        _problem = State(initialValue: MathProblem.make(step.difficulty, using: &rng))
    }

    var body: some View {
        VStack(spacing: 14) {
            Text("\(solved) of \(step.amount) solved").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft)
            Spacer(minLength: 0)
            Text(problem.text).font(.system(size: 44, weight: .bold, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
            Text(typed.isEmpty ? " " : typed)
                .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                .frame(maxWidth: .infinity, minHeight: 66)
                .background(.white, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(wrong ? Theme.accent : .clear, lineWidth: 3))
                .accessibilityLabel("Your answer: \(typed)")
            Text(wrong ? "Not quite. Here's another one." : " ").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            Spacer(minLength: 0)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9", "⌫", "0", "✓"], id: \.self) { k in
                    Button { press(k) } label: {
                        Text(k).font(.title.weight(.semibold)).foregroundStyle(k == "✓" ? .white : Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 58)
                            .background(k == "✓" ? Theme.ink : .white, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .accessibilityLabel(k == "⌫" ? "Delete" : k == "✓" ? "Check" : k)
                }
            }
        }
    }

    private func press(_ k: String) {
        switch k {
        case "⌫": if !typed.isEmpty { typed.removeLast() }
        case "✓":
            guard let value = Int(typed) else { return }
            typed = ""
            if value == problem.answer {
                wrong = false
                solved += 1
                if solved >= step.amount { done(); return }
            } else {
                wrong = true
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
            var rng = SystemRandomNumberGenerator()
            problem = MathProblem.make(step.difficulty, using: &rng)
        default:
            if typed.count < 5 { typed += k; wrong = false }
        }
    }
}

struct PhraseMission: View {
    @State private var phrase: String
    let done: () -> Void
    @State private var typed = ""
    @FocusState private var focus: Bool

    init(target: String, done: @escaping () -> Void) {
        _phrase = State(initialValue: target)
        self.done = done
    }

    var body: some View {
        let right = Phrase.correctPrefix(typed, phrase)
        let slipped = right < Phrase.clean(typed).count
        VStack(spacing: 18) {
            Text("Type this exactly").font(.title2.bold())
            (Text(String(phrase.prefix(right))).foregroundColor(Theme.good) + Text(String(phrase.dropFirst(right))))
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding().background(.white, in: RoundedRectangle(cornerRadius: 18))
            TextField("Start typing", text: $typed, axis: .vertical)
                .font(.title3).focused($focus)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .padding().background(.white, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(slipped ? Theme.accent : .clear, lineWidth: 3))
            Text(slipped ? "There's a mistake. Capitals and dots count." : " ").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            Spacer()
        }
        .onAppear { focus = true }
        .onChange(of: typed) { old, new in
            // Several letters at once means it was pasted.
            if new.count > old.count + 3 { typed = old; return }
            if new.contains("\n") { typed = new.replacingOccurrences(of: "\n", with: ""); return }
            if Phrase.matches(new, phrase) { focus = false; done() }
        }
    }
}

struct MoleMission: View {
    let need: Int
    let done: () -> Void
    @State private var hits = 0
    @State private var hole = 4
    @State private var left = 1.1
    @State private var bonked = false
    @State private var clock = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 20) {
            Text("Hit the mole").font(.title2.bold())
            Text("\(hits) of \(need)").font(.headline.monospacedDigit()).foregroundStyle(Theme.soft)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 14) {
                ForEach(0..<9, id: \.self) { i in
                    Button { tap(i) } label: {
                        ZStack {
                            Circle().fill(Color(hex: 0x6B4F3A))
                            Circle().fill(Color(hex: 0x4A3527)).padding(10)
                            if i == hole { Text(bonked ? "💥" : "🐹").font(.system(size: 52)).transition(.scale) }
                        }.aspectRatio(1, contentMode: .fit)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(i == hole ? "Mole" : "Empty hole")
                }
            }
            Text("A miss takes one hit away.").font(.subheadline).foregroundStyle(Theme.soft)
            Spacer()
        }
        .onReceive(clock) { _ in
            left -= 0.1
            if left <= 0 { move() }
        }
    }

    private func move() {
        hole = (0..<9).filter { $0 != hole }.randomElement()!
        left = max(0.65, 1.1 - Double(hits) * 0.02)
        bonked = false
    }

    private func tap(_ i: Int) {
        guard !bonked else { return }
        if i == hole {
            hits += 1
            bonked = true
            left = 0.2
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            if hits >= need { done() }
        } else { hits = max(0, hits - 1) }
    }
}

// MARK: Camera frame

struct CameraStage<Over: View>: View {
    @ObservedObject var camera: Camera
    let ask: String
    let emoji: String
    @ViewBuilder var over: Over

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28).fill(.black)
            switch camera.status {
            case .on: CameraPreview(session: camera.session).clipShape(RoundedRectangle(cornerRadius: 28))
            case .starting: ProgressView().tint(.white)
            case .denied:
                VStack(spacing: 14) {
                    Text("The camera is switched off for this app.").multilineTextAlignment(.center)
                    Button("Open Settings") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }.buttonStyle(.borderedProminent)
                }.foregroundStyle(.white).padding()
            case .missing: Text("No camera found. Use “I can't do this one”.").foregroundStyle(.white).multilineTextAlignment(.center).padding()
            }
            VStack {
                HStack(spacing: 10) {
                    Text(emoji).font(.largeTitle)
                    Text(ask).font(.headline).foregroundStyle(.white)
                    Spacer(minLength: 0)
                }
                .padding(14).background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 20)).padding(12)
                Spacer()
            }
            over
        }
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
    }
}

struct Note: View {
    var text: String
    var body: some View {
        if !text.isEmpty {
            Text(text).font(.headline).foregroundStyle(.white).multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 14)
        }
    }
}

// MARK: Photos

struct PhotoMission: View {
    @State private var targets: [PhotoTarget]
    let done: () -> Void
    @StateObject private var camera = Camera()
    @State private var index = 0
    @State private var busy = false
    @State private var note = ""

    init(targets: [PhotoTarget], done: @escaping () -> Void) {
        _targets = State(initialValue: targets)
        self.done = done
    }

    private var target: PhotoTarget { targets[min(index, targets.count - 1)] }
    private var emoji: String {
        switch target {
        case .bed: return "🛏️"
        case .sky: return "🌤️"
        case .grass: return "🌱"
        case .toilet: return "🚽"
        case .thing: return "🔎"
        }
    }

    var body: some View {
        CameraStage(camera: camera, ask: target.ask, emoji: emoji) {
            VStack(spacing: 14) {
                Spacer()
                Note(text: note)
                Button { Task { await shoot() } } label: {
                    ZStack {
                        Circle().fill(.white).frame(width: 74, height: 74)
                        Circle().stroke(.white, lineWidth: 4).frame(width: 88, height: 88)
                        if busy { ProgressView() }
                    }
                }
                .disabled(busy || camera.status != .on)
                .accessibilityLabel("Take the photo")
                .padding(.bottom, 20)
            }
        }
    }

    private func shoot() async {
        busy = true
        note = "Checking…"
        defer { busy = false }
        guard let picture = await camera.snap() else { note = "Hold still and try again."; return }
        let verdict = PhotoJudge.judge(target, seen: await Eyes.labels(in: picture))
        guard verdict == .yes else { note = verdict.message; return }
        if target == .bed, Eyes.hasBed, let d = await Eyes.bedDifference(picture), d > Eyes.bedLimit {
            note = "That doesn't look like your made bed yet. Stand where you stood for the first photo."
            return
        }
        index += 1
        note = index < targets.count ? "Got it! One more." : verdict.message
        if index >= targets.count { done() }
    }
}

struct BedSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = Camera()
    @State private var note = "Make your bed first, then stand where you'll stand every morning."
    var saved: () -> Void = {}

    var body: some View {
        CameraStage(camera: camera, ask: "Your made bed", emoji: "🛏️") {
            VStack {
                Spacer()
                Note(text: note)
                Button("Save this photo") {
                    Task {
                        guard let p = await camera.snap() else { return }
                        guard PhotoJudge.judge(.bed, seen: await Eyes.labels(in: p)) == .yes else { note = "I can't see a bed. Step back a little."; return }
                        if Eyes.saveBed(p) { saved(); dismiss() } else { note = "Could not save it. Try again." }
                    }
                }.buttonStyle(BigButton(color: Theme.accent)).padding(16)
            }
        }.padding(12).background(.black)
    }
}

// MARK: Exercise

struct ExerciseMission: View {
    let kind: ObjectiveKind
    let need: Int
    let done: () -> Void
    @StateObject private var camera = Camera(front: true, poses: true)
    @State private var run: ExerciseRun
    @State private var time = 0.0

    init(kind: ObjectiveKind, need: Int, done: @escaping () -> Void) {
        self.kind = kind
        self.need = need
        self.done = done
        _run = State(initialValue: ExerciseRun(kind, need: need))
    }

    private var note: String {
        if !run.counter.hint.isEmpty { return run.counter.hint }
        if run.startedAt == nil { return "Lean the phone against something and start. The clock runs from your first one." }
        if run.left(at: time) <= 0 { return "\(max(0, need - run.counter.reps)) more to go" }
        return run.left(at: time) < 5 ? "Almost there" : "Keep going"
    }

    var body: some View {
        CameraStage(camera: camera, ask: kind.title, emoji: kind.emoji) {
            VStack(spacing: 10) {
                Spacer()
                Text("\(run.counter.reps)").font(.system(size: 120, weight: .black, design: .rounded)).foregroundStyle(.white).shadow(radius: 8)
                Text("at least \(need)").font(.headline).foregroundStyle(.white).shadow(radius: 4)
                Spacer()
                Note(text: note)
                ProgressView(value: ExerciseRun.length - run.left(at: time), total: ExerciseRun.length).tint(Theme.gold).padding(20)
            }
        }
        .onAppear {
            camera.onPose = { pose, now in
                time = now
                if run.add(pose, at: now) { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                if run.finished(at: now) { camera.onPose = nil; done() }
            }
        }
    }
}

struct DanceMission: View {
    let seconds: Double
    let done: () -> Void
    @StateObject private var camera = Camera(front: true, poses: true)
    @State private var track: DanceTrack?
    @State private var meter = DanceMeter()
    @State private var moving = false

    var body: some View {
        if let track {
            CameraStage(camera: camera, ask: "Dance to “\(track.name)”", emoji: "🕺") {
                VStack {
                    Spacer()
                    Note(text: moving ? "Yes! Keep it up" : "Move more! It only counts while you dance.")
                    ProgressView(value: min(meter.danced, seconds), total: seconds).tint(Theme.gold).padding(20)
                }
            }
            .onAppear {
                if !Demo.on { SoundPlayer.shared.play(track.file) }
                camera.onPose = { pose, now in
                    moving = meter.add(pose, at: now)
                    if meter.danced >= seconds { camera.onPose = nil; SoundPlayer.shared.stop(track.file); done() }
                }
            }
            .onDisappear { SoundPlayer.shared.stop(track.file) }
        } else {
            VStack(spacing: 12) {
                Text("Pick your track").font(.title2.bold())
                ForEach(DanceTrack.all) { t in
                    Button { track = t } label: { Label(t.name, systemImage: "music.note") }.buttonStyle(BigButton())
                }
                Spacer()
            }
        }
    }
}

struct StepsMission: View {
    let need: Int
    let done: () -> Void
    @State private var steps = 0
    @State private var pedometer = CMPedometer()
    @State private var broken = !CMPedometer.isStepCountingAvailable()

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            ZStack {
                Circle().stroke(Theme.ink.opacity(0.1), lineWidth: 20)
                Circle().trim(from: 0, to: min(1, Double(steps) / Double(max(1, need))))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 20, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack { Text("\(steps)").font(.system(size: 70, weight: .bold, design: .rounded)); Text("of \(need) steps").foregroundStyle(Theme.soft) }
            }.frame(maxWidth: 260)
            Text(broken ? "Step counting is off. Allow Motion & Fitness in Settings, or use “I can't do this one”."
                        : "Take the phone with you. The number follows a few seconds behind.")
                .multilineTextAlignment(.center).foregroundStyle(Theme.soft)
            Spacer()
        }
        .onAppear {
            guard !broken else { return }
            pedometer.startUpdates(from: Date()) { info, error in
                DispatchQueue.main.async {
                    if error != nil { broken = true }
                    if let info { steps = info.numberOfSteps.intValue }
                    if steps >= need { pedometer.stopUpdates(); done() }
                }
            }
        }
        .onDisappear { pedometer.stopUpdates() }
    }
}

struct BarcodeMission: View {
    let code: String
    let done: () -> Void
    @StateObject private var camera = Camera(codes: true)
    @State private var note = ""

    var body: some View {
        CameraStage(camera: camera, ask: "Scan the item you chose", emoji: "🏷️") {
            VStack { Spacer(); Note(text: note).padding(.bottom, 24) }
        }
        .onChange(of: camera.code) { _, seen in
            guard let seen else { return }
            // Nothing saved yet: any code is fine.
            if code.isEmpty || seen == code { done() } else { note = "That's a different item." }
        }
    }
}

struct BarcodeSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = Camera(codes: true)
    let save: (String) -> Void
    var body: some View {
        CameraStage(camera: camera, ask: "Scan something far from your bed", emoji: "🏷️") { EmptyView() }
            .padding(12).background(.black)
            .onChange(of: camera.code) { _, seen in if let seen { save(seen); dismiss() } }
    }
}
