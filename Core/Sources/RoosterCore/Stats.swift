import Foundation

enum DayState { case none, won, missed }

struct WakeSummary: Equatable {
    var count = 0
    /// Minutes after midnight.
    var average: Double?
    var earliest: Double?
    var latest: Double?
    /// Plus or minus this many minutes.
    var spread: Double?
    var response: Double?
    var firstTry: Double?
}

enum Stats {
    static func days(_ records: [WakeRecord], calendar: Calendar = .current) -> [Date: DayState] {
        var out: [Date: DayState] = [:]
        for r in records where r.result != .covered {
            let day = calendar.startOfDay(for: r.firedAt)
            // One missed alarm spoils the day, even if a later one was won.
            if r.result == .missed || out[day] == .missed { out[day] = .missed } else { out[day] = .won }
        }
        return out
    }

    /// Mornings won in a row. Days without an alarm neither help nor break it.
    static func streaks(_ records: [WakeRecord], calendar: Calendar = .current) -> (now: Int, best: Int) {
        var run = 0, best = 0
        for (_, state) in days(records, calendar: calendar).sorted(by: { $0.key < $1.key }) {
            run = state == .won ? run + 1 : 0
            best = max(best, run)
        }
        return (run, best)
    }

    static func minutes(_ date: Date, calendar: Calendar = .current) -> Double {
        let c = calendar.dateComponents([.hour, .minute, .second], from: date)
        return Double(c.hour ?? 0) * 60 + Double(c.minute ?? 0) + Double(c.second ?? 0) / 60
    }

    /// The average on a clock face, so 23:50 and 00:10 average to midnight.
    static func clockAverage(_ m: [Double]) -> Double? {
        guard !m.isEmpty else { return nil }
        let k = 2 * Double.pi / 1440
        let s = m.reduce(0) { $0 + sin($1 * k) }, c = m.reduce(0) { $0 + cos($1 * k) }
        guard abs(s) + abs(c) > 1e-9 else { return m.reduce(0, +) / Double(m.count) }
        let a = atan2(s, c) / k
        return a < 0 ? a + 1440 : a
    }

    /// Shortest way from one time of day to another, in minutes, minus or plus.
    static func offset(_ m: Double, from base: Double) -> Double {
        var d = (m - base).truncatingRemainder(dividingBy: 1440)
        if d > 720 { d -= 1440 }
        if d < -720 { d += 1440 }
        return d
    }

    static func wins(_ records: [WakeRecord], from: Date?, to: Date) -> [WakeRecord] {
        records.filter { r in
            guard r.result == .won, let done = r.doneAt, done <= to else { return false }
            return from.map { done > $0 } ?? true
        }.sorted { $0.firedAt < $1.firedAt }
    }

    static func summary(_ wins: [WakeRecord], calendar: Calendar = .current) -> WakeSummary {
        let m = wins.compactMap { $0.doneAt.map { minutes($0, calendar: calendar) } }
        guard let avg = clockAverage(m) else { return WakeSummary() }
        let off = m.map { offset($0, from: avg) }
        func wrap(_ x: Double) -> Double { (x + 1440).truncatingRemainder(dividingBy: 1440) }
        let responses = wins.compactMap(\.response)
        return WakeSummary(count: m.count, average: avg, earliest: wrap(avg + off.min()!), latest: wrap(avg + off.max()!),
                           spread: (off.reduce(0) { $0 + $1 * $1 } / Double(off.count)).squareRoot(),
                           response: responses.isEmpty ? nil : responses.reduce(0, +) / Double(responses.count),
                           firstTry: Double(wins.filter { $0.swaps == 0 }.count) / Double(wins.count))
    }

    /// The chosen number of days, and the same number before them. nil days means everything.
    static func compare(_ records: [WakeRecord], days: Int?, now: Date, calendar: Calendar = .current)
        -> (now: WakeSummary, before: WakeSummary, wins: [WakeRecord]) {
        guard let days else {
            let w = wins(records, from: nil, to: now)
            return (summary(w, calendar: calendar), WakeSummary(), w)
        }
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: 1 - days, to: today)!
        let earlier = calendar.date(byAdding: .day, value: -days, to: start)!
        let w = wins(records, from: start, to: now)
        return (summary(w, calendar: calendar), summary(wins(records, from: earlier, to: start), calendar: calendar), w)
    }

    // MARK: Words

    static func clock(_ minutes: Double) -> String {
        let total = Int(minutes.rounded()) % 1440
        let h = total / 60, m = total % 60
        return "\(h % 12 == 0 ? 12 : h % 12):\(m < 10 ? "0" : "")\(m) \(h < 12 ? "AM" : "PM")"
    }

    static func length(minutes: Double) -> String {
        let t = Int(abs(minutes).rounded())
        return t >= 60 ? (t % 60 == 0 ? "\(t / 60)h" : "\(t / 60)h \(t % 60)m") : "\(t)m"
    }

    static func length(seconds: Double) -> String {
        let t = Int(seconds.rounded())
        return t >= 3600 ? length(minutes: seconds / 60) : t >= 60 ? "\(t / 60)m \(t % 60)s" : "\(t)s"
    }
}

// MARK: Awards

struct Award: Identifiable {
    var id: String
    var title: String
    var detail: String
    var emoji: String
    /// Progress and goal.
    var progress: (AppData, Calendar) -> (Int, Int)

    static let all: [Award] = {
        func wins(_ d: AppData) -> [WakeRecord] { d.records.filter { $0.result == .won } }
        func total(_ id: String, _ t: String, _ e: String, _ n: Int) -> Award {
            Award(id: id, title: t, detail: n == 1 ? "Win your first morning." : "Win \(n) mornings.", emoji: e) { d, _ in (wins(d).count, n) }
        }
        func streak(_ id: String, _ t: String, _ e: String, _ n: Int) -> Award {
            Award(id: id, title: t, detail: "Win \(n) mornings in a row.", emoji: e) { d, c in (Stats.streaks(d.records, calendar: c).best, n) }
        }
        func with(_ id: String, _ t: String, _ e: String, _ k: ObjectiveKind) -> Award {
            Award(id: id, title: t, detail: "Win a morning with \(k.title).", emoji: e) { d, _ in
                (wins(d).filter { $0.kinds.contains(k) && $0.swaps == 0 }.count, 1)
            }
        }
        return [
            total("first", "First Crow", "🐣", 1), total("ten", "Regular", "🥚", 10), total("fifty", "Seasoned", "🐔", 50),
            total("hundred", "Hundred Dawns", "💯", 100), total("year", "Whole Year", "🌍", 365),
            streak("s3", "Warming Up", "🔥", 3), streak("s7", "Full Week", "📅", 7), streak("s14", "Fortnight", "🗓️", 14),
            streak("s30", "Unbroken Month", "🏅", 30), streak("s100", "Unstoppable", "🏆", 100),
            Award(id: "early", title: "Before the Sun", detail: "Be up before 6 AM.", emoji: "🌄") { d, c in
                (wins(d).filter { r in r.doneAt.map { (180..<360).contains(Stats.minutes($0, calendar: c)) } ?? false }.count, 1)
            },
            Award(id: "fast", title: "Out Like a Shot", detail: "Finish within 60 seconds.", emoji: "⏱️") { d, _ in
                (wins(d).filter { ($0.response ?? 999) <= 60 }.count, 1)
            },
            Award(id: "stack", title: "Stacked", detail: "Finish three objectives in one morning.", emoji: "🥞") { d, _ in
                (wins(d).filter { $0.kinds.count >= 3 }.count, 1)
            },
            Award(id: "weekend", title: "No Days Off", detail: "Win a Saturday and a Sunday.", emoji: "🛋️") { d, c in
                (Set(wins(d).map { c.component(.weekday, from: $0.firedAt) }).intersection([1, 7]).count, 2)
            },
            Award(id: "all", title: "Tried Everything", detail: "Win with every objective at least once.", emoji: "🎯") { d, _ in
                (Set(wins(d).filter { $0.swaps == 0 }.flatMap(\.kinds)).count, ObjectiveKind.allCases.count)
            },
            Award(id: "pledge", title: "Signed", detail: "Sign your pledge.", emoji: "✍️") { d, _ in
                (d.settings.pledgeSignedAt == nil ? 0 : 1, 1)
            },
            with("toilet", "Royal Flush", "👑", .toilet), with("bed", "Hospital Corners", "🛏️", .bed),
            with("grass", "Dewy Feet", "🌱", .grass), with("sky", "Head Up", "☁️", .sky),
            with("math", "Sum Total", "🧮", .math), with("push", "Floor Work", "💪", .pushUps),
            with("dance", "Kitchen Disco", "🪩", .dance), with("hunt", "Finders Keepers", "🔎", .hunt),
        ]
    }()

    /// Awards reached but not handed out yet.
    static func fresh(_ data: AppData, calendar: Calendar = .current) -> [Award] {
        all.filter { a in
            guard data.awards[a.id] == nil else { return false }
            let (have, need) = a.progress(data, calendar)
            return have >= need
        }
    }
}
