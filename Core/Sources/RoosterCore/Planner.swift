import Foundation

/// One system alarm that should exist right now.
struct PlannedRing: Equatable {
    enum When: Equatable {
        case fixed(Date)
        case weekly(hour: Int, minute: Int, weekdays: [Int])
    }
    var id: UUID
    var when: When
    var title: String
    var soundID: String
    var alarmID: UUID
}

/// Decides which system alarms must exist. Knows nothing about AlarmKit, so it can be tested anywhere.
enum Planner {
    /// Backups behind an alarm nobody has touched. Far apart on purpose: developers report that iOS mutes an
    /// alarm that is still ringing when the same app's next one comes due.
    static let backups: [TimeInterval] = [5, 10, 20, 30].map { $0 * 60 }
    /// Backups after Stop was tapped, or while the objective is open. Nothing is ringing then, so the first is soon.
    static let chain: [TimeInterval] = [1, 6, 12, 20, 30].map { $0 * 60 }
    static let followUpDelay: TimeInterval = 10 * 60
    /// How long an unfinished ring still opens its objective. After that it is a missed morning.
    static let window: TimeInterval = 2 * 3600
    /// How many upcoming alarms get a backup chain. iOS limits how many alarms an app may hold.
    static let chainedAlarms = 3

    // MARK: Times

    static func nextFire(of alarm: AlarmItem, after date: Date, calendar: Calendar = .current) -> Date? {
        if alarm.weekdays.isEmpty {
            guard let once = alarm.onceAt, once > date else { return nil }
            return once
        }
        return alarm.weekdays.compactMap { day in
            calendar.nextDate(after: date,
                              matching: DateComponents(hour: alarm.hour, minute: alarm.minute, second: 0, weekday: day),
                              matchingPolicy: .nextTime)
        }.min()
    }

    /// Call when an alarm is switched on or changed.
    static func armed(_ alarm: AlarmItem, now: Date, calendar: Calendar = .current) -> AlarmItem {
        var a = alarm
        a.armedAt = now
        a.onceAt = a.weekdays.isEmpty
            ? calendar.nextDate(after: now, matching: DateComponents(hour: a.hour, minute: a.minute, second: 0),
                                matchingPolicy: .nextTime)
            : nil
        return a
    }

    static func key(_ alarmID: UUID, _ fire: Date) -> String {
        "\(alarmID.uuidString)|\(Int((fire.timeIntervalSince1970 / 60).rounded(.down)))"
    }

    // MARK: What rang

    /// Every ring between two moments, oldest first.
    static func fires(of alarm: AlarmItem, from: Date, through: Date, calendar: Calendar = .current) -> [Date] {
        guard alarm.enabled else { return [] }
        var out: [Date] = []
        var cursor = max(from, alarm.armedAt)
        while let next = nextFire(of: alarm, after: cursor, calendar: calendar), next <= through, out.count < 400 {
            out.append(next)
            cursor = next
        }
        return out
    }

    /// The oldest ring that still needs its objective.
    static func due(_ data: AppData, now: Date, calendar: Calendar = .current) -> (AlarmItem, Date)? {
        let done = Set(data.records.map(\.key))
        return data.alarms.flatMap { alarm in
            fires(of: alarm, from: now.addingTimeInterval(-window), through: now, calendar: calendar)
                .filter { !done.contains(key(alarm.id, $0)) }
                .map { (alarm, $0) }
        }.min { $0.1 < $1.1 }
    }

    /// Rings nobody ever finished, now too old to finish.
    static func missed(_ data: AppData, now: Date, calendar: Calendar = .current) -> [WakeRecord] {
        let done = Set(data.records.map(\.key))
        let end = now.addingTimeInterval(-window)
        // Never look at the same days twice: after a flight they would look like different, missed ones.
        let start = max(end.addingTimeInterval(-60 * 86400), data.checkedThrough ?? .distantPast)
        guard start < end else { return [] }
        return data.alarms.flatMap { alarm -> [WakeRecord] in
            fires(of: alarm, from: start, through: end, calendar: calendar).compactMap { fire in
                let k = key(alarm.id, fire)
                if done.contains(k) || data.session?.key == k { return nil }
                return WakeRecord(key: k, alarmID: alarm.id, firedAt: fire, doneAt: nil, result: .missed,
                                  kinds: alarm.steps.map(\.kind))
            }
        }.sorted { $0.firedAt < $1.firedAt }
    }

    // MARK: What must be scheduled

    static func plan(_ data: AppData, now: Date, calendar: Calendar = .current) -> [PlannedRing] {
        var out: [PlannedRing] = []

        func add(_ date: Date, _ tag: String, _ title: String, _ sound: String, _ alarmID: UUID) {
            guard date > now else { return }
            out.append(PlannedRing(id: stableID("\(tag)|\(alarmID)|\(Int(date.timeIntervalSince1970))|\(sound)|\(title)"),
                                   when: .fixed(date), title: title, soundID: sound, alarmID: alarmID))
        }

        // The ring in progress comes first: it must never lose its place to a limit.
        if let s = data.session {
            for offset in chain { add(s.chainBase.addingTimeInterval(offset), "again", s.title, s.soundID, s.alarmID) }
        }

        let active = data.alarms.filter(\.enabled)
        let upcoming = active
            .compactMap { a in nextFire(of: a, after: now, calendar: calendar).map { (a, $0) } }
            .sorted { $0.1 < $1.1 }

        for (a, fire) in upcoming {
            if a.weekdays.isEmpty {
                add(fire, "main", a.title, a.soundID, a.id)
            } else {
                let days = a.weekdays.sorted()
                let tag = "weekly|\(a.id)|\(a.hour):\(a.minute)|\(days)|\(a.soundID)|\(a.title)"
                out.append(PlannedRing(id: stableID(tag), when: .weekly(hour: a.hour, minute: a.minute, weekdays: days),
                                       title: a.title, soundID: a.soundID, alarmID: a.id))
            }
        }

        if let f = data.followUp {
            for offset in [0] + backups.prefix(2) {
                add(f.at.addingTimeInterval(offset), "followup", "Still up?", f.soundID, f.alarmID)
            }
        }
        if let t = data.test, let a = data.alarms.first(where: { $0.id == t.alarmID }) {
            for offset in [0] + backups.prefix(1) { add(t.at.addingTimeInterval(offset), "test", a.title, a.soundID, a.id) }
        }

        for (a, fire) in upcoming.prefix(chainedAlarms) {
            for offset in backups { add(fire.addingTimeInterval(offset), "chain", a.title, a.soundID, a.id) }
        }

        var seen = Set<UUID>()
        return out.filter { seen.insert($0.id).inserted }
    }

    /// The same words always give the same id, so planning twice changes nothing.
    static func stableID(_ text: String) -> UUID {
        func fnv(_ seed: UInt64) -> UInt64 {
            var h = seed
            for b in text.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
            h ^= h >> 32; h = h &* 0xd6e8feb86659fd93; h ^= h >> 32
            return h
        }
        let a = fnv(0xcbf29ce484222325), b = fnv(0x9e3779b97f4a7c15)
        func byte(_ v: UInt64, _ i: UInt64) -> UInt8 { UInt8(truncatingIfNeeded: v >> (i * 8)) }
        return UUID(uuid: (byte(a, 0), byte(a, 1), byte(a, 2), byte(a, 3), byte(a, 4), byte(a, 5),
                           (byte(a, 6) & 0x0f) | 0x50, byte(a, 7), (byte(b, 0) & 0x3f) | 0x80, byte(b, 1),
                           byte(b, 2), byte(b, 3), byte(b, 4), byte(b, 5), byte(b, 6), byte(b, 7)))
    }
}

// MARK: Changes to the data

extension AppData {
    /// Looks at the clock and opens, or keeps, the ring that needs finishing. Returns true if anything changed.
    @discardableResult
    mutating func catchUp(now: Date, calendar: Calendar = .current) -> Bool {
        let before = self
        records.append(contentsOf: Planner.missed(self, now: now, calendar: calendar))
        // Moved in steps of an hour, so opening the app does not rewrite the file each time.
        let settled = now.addingTimeInterval(-Planner.window)
        if checkedThrough.map({ settled.timeIntervalSince($0) > 3600 }) ?? true { checkedThrough = settled }
        if let t = test, now.timeIntervalSince(t.at) > Planner.window { test = nil }

        // A ring left alone for too long is a missed morning.
        if let s = session, now.timeIntervalSince(s.firedAt) > Planner.window {
            if !s.isTest, !records.contains(where: { $0.key == s.key }) {
                records.append(WakeRecord(key: s.key, alarmID: s.alarmID, firedAt: s.firedAt, doneAt: nil,
                                          result: .missed, kinds: s.steps.map(\.kind), swaps: s.swaps))
            }
            session = nil
        }

        if session == nil, let (alarm, fire) = Planner.due(self, now: now, calendar: calendar) {
            session = RingSession(key: Planner.key(alarm.id, fire), alarmID: alarm.id, title: alarm.title,
                                  soundID: alarm.soundID, firedAt: fire,
                                  steps: alarm.steps.isEmpty ? [ObjectiveStep(.math)] : alarm.steps,
                                  followUp: alarm.followUp, chainBase: now)
            followUp = nil
            test = nil
        }
        if session == nil, let t = test, t.at <= now, let a = alarms.first(where: { $0.id == t.alarmID }) {
            session = RingSession(key: "test|\(Int(t.at.timeIntervalSince1970))", alarmID: a.id, title: a.title,
                                  soundID: a.soundID, firedAt: t.at, steps: a.steps.isEmpty ? [ObjectiveStep(.math)] : a.steps,
                                  followUp: false, chainBase: now, isTest: true)
            test = nil
        }
        if let f = followUp, now.timeIntervalSince(f.at) > Planner.window { followUp = nil }

        // One-time alarms switch themselves off once they are settled.
        for i in alarms.indices where alarms[i].enabled && alarms[i].weekdays.isEmpty {
            guard let once = alarms[i].onceAt, once <= now else { continue }
            let k = Planner.key(alarms[i].id, once)
            if records.contains(where: { $0.key == k }) { alarms[i].enabled = false }
        }
        return self != before
    }

    /// Finishes the current objective. Returns true when that was the last one.
    mutating func finishStep(now: Date, calendar: Calendar = .current) -> Bool {
        guard var s = session else { return false }
        s.index += 1
        guard s.index >= s.steps.count else { session = s; return false }

        if !s.isTest {
            records.append(WakeRecord(key: s.key, alarmID: s.alarmID, firedAt: s.firedAt, doneAt: now, result: .won,
                                      kinds: s.steps.map(\.kind), swaps: s.swaps))
            // Alarms that rang meanwhile are settled too: the user is up.
            while let (other, fire) = Planner.due(self, now: now, calendar: calendar) {
                records.append(WakeRecord(key: Planner.key(other.id, fire), alarmID: other.id, firedAt: fire,
                                          doneAt: now, result: .covered))
            }
            if s.followUp {
                followUp = FollowUp(key: s.key, alarmID: s.alarmID, title: s.title, soundID: s.soundID,
                                    at: now.addingTimeInterval(Planner.followUpDelay), steps: s.steps)
            }
        }
        session = nil
        catchUp(now: now, calendar: calendar)
        return true
    }

    mutating func swapStep() {
        guard var s = session, s.steps.indices.contains(s.index) else { return }
        s.steps[s.index] = .standIn
        s.swaps += 1
        session = s
    }
}
