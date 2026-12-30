import SwiftUI

/// Made-up data for the automatic screen photos. Only in test builds, and never saved.
enum Demo {
    static let screen: String? = {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-demo"), i + 1 < a.count { return a[i + 1] }
        #endif
        return nil
    }()
    static var on: Bool { screen != nil }
    static var tab: Int { ["alarms": 1, "editor": 1, "analytics": 2, "settings": 3][screen ?? ""] ?? 0 }
    static var page: HomeView.Page? { screen.flatMap { HomeView.Page(rawValue: $0) } }
    static var editor: AlarmItem? { screen == "editor" ? data?.alarms.first : nil }

    static let data: AppData? = {
        guard let screen, screen != "onboarding" else { return screen == nil ? nil : AppData() }
        let cal = Calendar.current, now = Date()
        var d = AppData()
        d.settings.onboarded = true
        var a = AlarmItem()
        a.weekdays = Set(1...7); a.steps = [ObjectiveStep(.math), ObjectiveStep(.pushUps)]; a.followUp = true
        a = Planner.armed(a, now: now)
        var b = AlarmItem()
        b.hour = 9; b.minute = 30; b.weekdays = [1, 7]; b.label = "Weekend"; b.steps = [ObjectiveStep(.toilet)]; b.soundID = "rooster"; b.enabled = false
        d.alarms = [a, b]
        for i in 1...24 where i != 11 {
            let fire = cal.date(bySettingHour: 7, minute: 0, second: 0, of: cal.date(byAdding: .day, value: -i, to: now)!)!
            let missed = i == 16
            d.records.append(WakeRecord(key: "demo\(i)", alarmID: a.id, firedAt: fire,
                                        doneAt: missed ? nil : fire.addingTimeInterval(Double(60 + (i * 137) % 900)), result: missed ? .missed : .won,
                                        kinds: [.math, i % 3 == 0 ? .toilet : .pushUps]))
        }
        for w in Award.fresh(d) { d.awards[w.id] = now }
        if screen.hasPrefix("ring-") {
            let kind = ObjectiveKind(rawValue: String(screen.dropFirst(5))) ?? .math
            d.session = RingSession(key: "demo", alarmID: a.id, title: a.title, soundID: a.soundID, firedAt: now.addingTimeInterval(-40),
                                    steps: [ObjectiveStep(kind), ObjectiveStep(.hunt)], followUp: false, chainBase: now)
        }
        return d
    }()
}
