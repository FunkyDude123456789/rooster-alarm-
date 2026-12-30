import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI

struct RingMetadata: AlarmMetadata {}

/// Runs when the user taps Stop or Open on Apple's alarm screen. Both lead to the objective.
struct FaceTheMorningIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Open the objective"
    static var isDiscoverable: Bool = false
    static var openAppWhenRun: Bool = true

    init() {}

    func perform() async throws -> some IntentResult {
        await MainActor.run { Store.shared.wake() }
        return .result()
    }
}

/// Makes the alarms iOS holds match the plan.
@MainActor
final class RingScheduler {
    private let manager = AlarmManager.shared
    private var wanted: [PlannedRing] = []
    private var report: (String?) -> Void = { _ in }
    private var working = false
    private var again = false

    var allowed: Bool { manager.authorizationState == .authorized }

    func ask() async -> Bool {
        if manager.authorizationState == .notDetermined { _ = try? await manager.requestAuthorization() }
        return allowed
    }

    /// Speaks once each time another alarm starts going off. Not on every change: reacting to a ring
    /// changes the alarms too, and that would go round in circles.
    var ringing: AsyncStream<Void> {
        AsyncStream { out in
            let task = Task { @MainActor in
                var before = Set<UUID>()
                for await list in AlarmManager.shared.alarmUpdates {
                    let loud = Set(list.filter { $0.state == .alerting }.map(\.id))
                    if !loud.subtracting(before).isEmpty { out.yield(()) }
                    before = loud
                }
                out.finish()
            }
            out.onTermination = { _ in task.cancel() }
        }
    }

    private var held: [Alarm] { (try? manager.alarms) ?? [] }

    /// Stops the sound of the system alarm. A repeating alarm stays set for its next day.
    func silence() {
        for a in held where a.state == .alerting { try? manager.stop(id: a.id) }
    }

    func sync(_ plan: [PlannedRing], report: @escaping (String?) -> Void) {
        wanted = plan
        self.report = report
        guard allowed else { return }
        if working { again = true; return }
        working = true
        Task { @MainActor in
            repeat {
                again = false
                await work()
            } while again
            working = false
        }
    }

    private func work() async {
        let plan = wanted
        let have = Set(held.map(\.id))
        var failed: [PlannedRing] = []
        var error: String?

        // New ones first, old ones after, so there is never a moment without a backup.
        for ring in plan where !have.contains(ring.id) {
            do { try await add(ring) } catch { failed.append(ring) }
        }
        let keep = Set(plan.map(\.id))
        for a in held where !keep.contains(a.id) && a.state != .alerting { try? manager.cancel(id: a.id) }

        for ring in failed {
            if case .fixed(let date) = ring.when, date <= Date() { continue }
            do { try await add(ring) } catch let e { error = "iOS refused an alarm: \(e.localizedDescription)"; break }
        }
        report(error)
    }

    private func add(_ ring: PlannedRing) async throws {
        let title = LocalizedStringResource(stringLiteral: ring.title)
        let open = AlarmButton(text: "Get up", textColor: .white, systemImageName: "figure.walk")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title, secondaryButton: open, secondaryButtonBehavior: .custom)
        } else {
            alert = AlarmPresentation.Alert(title: title,
                                            stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"),
                                            secondaryButton: open, secondaryButtonBehavior: .custom)
        }
        let attributes = AlarmAttributes<RingMetadata>(presentation: AlarmPresentation(alert: alert), metadata: RingMetadata(),
                                                       tintColor: Theme.accent)
        let schedule: Alarm.Schedule
        switch ring.when {
        case .fixed(let date):
            schedule = .fixed(date)
        case .weekly(let hour, let minute, let days):
            let names: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
            schedule = .relative(Alarm.Schedule.Relative(time: Alarm.Schedule.Relative.Time(hour: hour, minute: minute),
                                                         repeats: .weekly(days.map { names[$0 - 1] })))
        }
        let configuration = AlarmManager.AlarmConfiguration<RingMetadata>.alarm(
            schedule: schedule, attributes: attributes, stopIntent: FaceTheMorningIntent(),
            secondaryIntent: FaceTheMorningIntent(), sound: .named(AlarmSound.named(ring.soundID).file))
        _ = try await manager.schedule(id: ring.id, configuration: configuration)
    }
}
