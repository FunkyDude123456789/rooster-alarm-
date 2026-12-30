import SwiftUI

struct Win: Equatable {
    var streak: Int
    var took: TimeInterval
    var awards: [String]
    var isTest: Bool
}

/// All the app's data. Kept in one file on the phone and nowhere else.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published private(set) var data = AppData()
    @Published var win: Win?
    @Published private(set) var now = Date()
    @Published private var fileProblem: String?
    @Published private var ringProblem: String?
    var problem: String? { ringProblem ?? fileProblem }

    private var loaded = false
    private var watching = false
    private let scheduler = RingScheduler()

    private var file: URL {
        URL.applicationSupportDirectory.appendingPathComponent("rooster.json")
    }

    private init() { load() }

    // MARK: File

    private func load() {
        if let fake = Demo.data { data = fake; loaded = true; return }
        guard FileManager.default.fileExists(atPath: file.path) else { loaded = true; return }
        // Unreadable just after a restart, before the first unlock. Never overwrite it then.
        guard let raw = try? Data(contentsOf: file) else { return }
        if let d = try? JSONDecoder().decode(AppData.self, from: raw) {
            data = d
        } else {
            let copy = file.deletingLastPathComponent().appendingPathComponent("rooster-unreadable.json")
            try? FileManager.default.removeItem(at: copy)
            try? FileManager.default.moveItem(at: file, to: copy)
            fileProblem = "Your saved alarms could not be read. Please set them again."
        }
        loaded = true
    }

    private func save() {
        guard loaded, !Demo.on else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(data).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch { fileProblem = "Could not save: \(error.localizedDescription)" }
    }

    /// The only way to change anything: saves, then makes the system alarms match.
    func change(_ edit: (inout AppData) -> Void) {
        var d = data
        edit(&d)
        guard d != data else { return }
        data = d
        save()
        sync()
    }

    // MARK: Ringing

    func start() async {
        wake()
        guard !watching, !Demo.on else { return }
        watching = true
        defer { watching = false }
        for await _ in scheduler.ringing { wake() }
    }

    /// Runs when the app opens, when Stop or Open is tapped, and when an alarm goes off.
    func wake() {
        if !loaded { load() }
        guard loaded, !Demo.on else { return }
        now = Date()
        var d = data
        d.catchUp(now: now)
        if d.session != nil { d.session?.chainBase = now }
        if d != data { data = d; save() }
        sync()
    }

    /// Called once the app's own sound is really playing. Until then Apple's alarm keeps ringing.
    func takeOver() { if !Demo.on { scheduler.silence() } }

    func tick() {
        now = Date()
        guard loaded, !Demo.on else { return }
        if let s = data.session {
            // Nobody came for two hours: write it down as missed and stop.
            if now.timeIntervalSince(s.firedAt) > Planner.window { wake() }
            return
        }
        if Planner.due(data, now: now) != nil || (data.test.map { $0.at <= now } ?? false) { wake() }
    }

    /// Keeps the backup alarms a minute ahead while the objective is open.
    func heartbeat() { change { $0.session?.chainBase = Date() } }

    private func sync() {
        guard !Demo.on, loaded else { return }
        scheduler.sync(Planner.plan(data, now: Date())) { [weak self] in self?.ringProblem = $0 }
    }

    var followUpDue: Bool { data.followUp.map { $0.at <= now } ?? false }

    /// Something has to cover the whole screen now.
    var mustShow: Bool { data.session != nil || followUpDue }

    func finishStep() {
        guard let s = data.session else { return }
        let end = Date()
        change { d in
            guard d.finishStep(now: end) else { return }
            for a in Award.fresh(d) { d.awards[a.id] = end }
        }
        guard data.session?.key != s.key else { return }
        scheduler.silence()
        win = Win(streak: Stats.streaks(data.records).now, took: end.timeIntervalSince(s.firedAt),
                  awards: data.awards.filter { $0.value == end }.map(\.key).sorted(), isTest: s.isTest)
    }

    func swapStep() { change { $0.swapStep() } }

    func confirmUp() {
        change { $0.followUp = nil }
        scheduler.silence()
    }

    // MARK: Alarms

    func put(_ alarm: AlarmItem) {
        let armed = Planner.armed(alarm, now: Date())
        change { d in
            if let i = d.alarms.firstIndex(where: { $0.id == alarm.id }) { d.alarms[i] = armed } else { d.alarms.append(armed) }
            d.alarms.sort { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
        }
    }

    func setOn(_ id: UUID, _ on: Bool) {
        change { d in
            guard let i = d.alarms.firstIndex(where: { $0.id == id }) else { return }
            if on { d.alarms[i] = Planner.armed(d.alarms[i], now: Date()) }
            d.alarms[i].enabled = on
        }
    }

    func delete(_ id: UUID) { change { $0.alarms.removeAll { $0.id == id } } }

    func testRing(_ id: UUID) { change { $0.test = TestRing(alarmID: id, at: Date().addingTimeInterval(15)) } }

    var next: (AlarmItem, Date)? {
        data.alarms.filter(\.enabled)
            .compactMap { a in Planner.nextFire(of: a, after: now).map { (a, $0) } }
            .min { $0.1 < $1.1 }
    }

    func handOutAwards() {
        change { d in for a in Award.fresh(d) { d.awards[a.id] = Date() } }
    }

    func askPermission() async -> Bool {
        let ok = await scheduler.ask()
        if ok { sync() }
        return ok
    }
    var allowed: Bool { scheduler.allowed }
}
