import XCTest
@testable import RoosterCore

final class PlannerTests: XCTestCase {
    var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/New_York")!; return c }()
    /// 2027-01-04 is a Monday.
    func at(_ day: Int, _ h: Int, _ m: Int, _ s: Int = 0, month: Int = 1) -> Date {
        cal.date(from: DateComponents(year: 2027, month: month, day: day, hour: h, minute: m, second: s))!
    }
    func weekdayAlarm(armed: Date? = nil) -> AlarmItem {
        var a = AlarmItem(); a.weekdays = Set(2...6); a.armedAt = armed ?? at(2, 0, 0); return a
    }

    func testNextFire() {
        let a = weekdayAlarm()
        XCTAssertEqual(Planner.nextFire(of: a, after: at(4, 6, 59), calendar: cal), at(4, 7, 0))
        XCTAssertEqual(Planner.nextFire(of: a, after: at(4, 7, 0), calendar: cal), at(5, 7, 0))
        XCTAssertEqual(Planner.nextFire(of: a, after: at(8, 7, 0), calendar: cal), at(11, 7, 0), "Friday goes to Monday")
    }

    func testClockChangeKeepsSeven() {
        var a = weekdayAlarm(); a.weekdays = Set(1...7)
        // Clocks go forward on 14 March 2027.
        XCTAssertEqual(Planner.nextFire(of: a, after: at(13, 8, 0, month: 3), calendar: cal), at(14, 7, 0, month: 3))
    }

    func testOnceArmsForTomorrowWhenPassed() {
        let a = Planner.armed(AlarmItem(), now: at(4, 9, 0), calendar: cal)
        XCTAssertEqual(a.onceAt, at(5, 7, 0))
        XCTAssertEqual(Planner.armed(AlarmItem(), now: at(4, 5, 0), calendar: cal).onceAt, at(4, 7, 0))
    }

    func testRingOpensSessionAndStopKeepsRinging() {
        var d = AppData(); d.alarms = [weekdayAlarm()]
        d.catchUp(now: at(4, 6, 59), calendar: cal)
        XCTAssertNil(d.session)
        d.catchUp(now: at(4, 7, 0, 20), calendar: cal)
        XCTAssertEqual(d.session?.firedAt, at(4, 7, 0))
        let again = Planner.plan(d, now: at(4, 7, 0, 20), calendar: cal).compactMap { r -> Date? in
            if case .fixed(let x) = r.when, x < at(4, 8, 0) { return x }; return nil
        }
        XCTAssertEqual(again.count, Planner.chain.count)
        XCTAssertEqual(again.min(), at(4, 7, 1, 20))
    }

    func testWinningRemovesTodaysChainOnly() {
        var d = AppData(); d.alarms = [weekdayAlarm()]
        d.catchUp(now: at(4, 7, 0, 20), calendar: cal)
        XCTAssertTrue(d.finishStep(now: at(4, 7, 3), calendar: cal))
        XCTAssertNil(d.session)
        XCTAssertEqual(d.records.map(\.result), [.won])
        let plan = Planner.plan(d, now: at(4, 7, 3), calendar: cal)
        for r in plan { if case .fixed(let x) = r.when { XCTAssertGreaterThan(x, at(5, 7, 0)) } }
        XCTAssertEqual(plan.filter { if case .weekly = $0.when { return true }; return false }.count, 1)
        d.catchUp(now: at(4, 7, 10), calendar: cal)
        XCTAssertNil(d.session, "A finished ring must not come back")
    }

    func testStackNeedsEveryObjective() {
        var a = weekdayAlarm(); a.steps = [ObjectiveStep(.math), ObjectiveStep(.pushUps), ObjectiveStep(.hunt)]
        var d = AppData(); d.alarms = [a]
        d.catchUp(now: at(4, 7, 1), calendar: cal)
        XCTAssertFalse(d.finishStep(now: at(4, 7, 2), calendar: cal))
        XCTAssertFalse(d.finishStep(now: at(4, 7, 3), calendar: cal))
        XCTAssertNotNil(d.session)
        XCTAssertTrue(d.finishStep(now: at(4, 7, 4), calendar: cal))
    }

    func testForceQuitResumesSameObjective() throws {
        var a = weekdayAlarm(); a.steps = [ObjectiveStep(.math), ObjectiveStep(.mole)]
        var d = AppData(); d.alarms = [a]
        d.catchUp(now: at(4, 7, 1), calendar: cal)
        _ = d.finishStep(now: at(4, 7, 2), calendar: cal)
        var back = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(d))
        back.catchUp(now: at(4, 7, 5), calendar: cal)
        XCTAssertEqual(back.session?.index, 1)
        XCTAssertEqual(back.session?.current?.kind, .mole)
    }

    func testMissedMornings() {
        var d = AppData(); d.alarms = [weekdayAlarm(armed: at(4, 0, 0))]
        d.catchUp(now: at(6, 12, 0), calendar: cal)
        XCTAssertEqual(d.records.map(\.result), [.missed, .missed, .missed])
        d.catchUp(now: at(6, 12, 5), calendar: cal)
        XCTAssertEqual(d.records.count, 3, "Counted once")
    }

    func testSwitchingOnLateIsNotMissed() {
        var d = AppData(); d.alarms = [Planner.armed(weekdayAlarm(), now: at(4, 7, 30), calendar: cal)]
        d.catchUp(now: at(4, 7, 31), calendar: cal)
        XCTAssertNil(d.session); XCTAssertTrue(d.records.isEmpty)
    }

    func testAbandonedRingBecomesMissedOnce() {
        var d = AppData(); d.alarms = [weekdayAlarm(armed: at(4, 0, 0))]
        d.catchUp(now: at(4, 7, 1), calendar: cal)
        d.catchUp(now: at(4, 9, 30), calendar: cal)
        XCTAssertNil(d.session)
        XCTAssertEqual(d.records.map(\.result), [.missed])
    }

    func testOnceSwitchesItselfOff() {
        var d = AppData(); d.alarms = [Planner.armed(AlarmItem(), now: at(4, 5, 0), calendar: cal)]
        d.catchUp(now: at(4, 7, 0, 5), calendar: cal)
        XCTAssertTrue(d.alarms[0].enabled)
        XCTAssertTrue(d.finishStep(now: at(4, 7, 2), calendar: cal))
        XCTAssertFalse(d.alarms[0].enabled)
        XCTAssertTrue(Planner.plan(d, now: at(4, 7, 2), calendar: cal).isEmpty)
    }

    func testOnceDuringAnotherRingIsNotLost() {
        var once = AlarmItem(); once.minute = 5
        var d = AppData(); d.alarms = [weekdayAlarm(), Planner.armed(once, now: at(4, 5, 0), calendar: cal)]
        d.catchUp(now: at(4, 7, 1), calendar: cal)
        d.catchUp(now: at(4, 7, 6), calendar: cal)
        XCTAssertTrue(d.finishStep(now: at(4, 7, 7), calendar: cal))
        XCTAssertEqual(Set(d.records.map(\.result)), [.won, .covered])
        XCTAssertNil(d.session)
        XCTAssertFalse(d.alarms[1].enabled)
    }

    func testFollowUp() {
        var a = weekdayAlarm(); a.followUp = true
        var d = AppData(); d.alarms = [a]
        d.catchUp(now: at(4, 7, 1), calendar: cal)
        _ = d.finishStep(now: at(4, 7, 3), calendar: cal)
        XCTAssertEqual(d.followUp?.at, at(4, 7, 13))
        let rings = Planner.plan(d, now: at(4, 7, 3), calendar: cal).filter { $0.title == "Still up?" }
        XCTAssertEqual(rings.count, 1 + 2)
    }

    func testTestRingIsNeverCounted() {
        var d = AppData(); let a = weekdayAlarm(armed: at(4, 12, 0)); d.alarms = [a]
        d.test = TestRing(alarmID: a.id, at: at(4, 12, 0, 15))
        XCTAssertTrue(Planner.plan(d, now: at(4, 12, 0), calendar: cal).contains { $0.when == .fixed(at(4, 12, 0, 15)) })
        d.catchUp(now: at(4, 12, 0, 20), calendar: cal)
        XCTAssertEqual(d.session?.isTest, true)
        XCTAssertTrue(d.finishStep(now: at(4, 12, 1), calendar: cal))
        XCTAssertTrue(d.records.isEmpty)
    }

    func testFlyingWestKeepsTheStreak() {
        var d = AppData(); d.alarms = [weekdayAlarm(armed: at(4, 0, 0))]
        for day in 4...8 {
            d.catchUp(now: at(day, 7, 1), calendar: cal)
            XCTAssertTrue(d.finishStep(now: at(day, 7, 2), calendar: cal))
        }
        d.catchUp(now: at(8, 13, 0), calendar: cal)
        var la = cal; la.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        d.catchUp(now: at(9, 12, 0), calendar: la)
        XCTAssertEqual(d.records.filter { $0.result == .missed }.count, 0)
        XCTAssertEqual(Stats.streaks(d.records, calendar: la).now, 5)
    }

    func testOldTestRingIsForgotten() {
        var d = AppData(); let a = weekdayAlarm(armed: at(4, 12, 0)); d.alarms = [a]
        d.test = TestRing(alarmID: a.id, at: at(4, 12, 1))
        d.catchUp(now: at(4, 20, 0), calendar: cal)
        XCTAssertNil(d.test); XCTAssertNil(d.session)
    }

    func testOldFilesStillOpen() throws {
        let raw = #"{"alarms":[],"records":[],"awards":{},"settings":{"onboarded":true,"keepVolumeUp":true,"pledgeName":"","pledgeStrokes":[]}}"#
        XCTAssertNil(try JSONDecoder().decode(AppData.self, from: Data(raw.utf8)).checkedThrough)
    }

    func testPlanIsStableAndSmall() {
        var d = AppData()
        for i in 0..<10 { var a = weekdayAlarm(); a.id = UUID(); a.minute = i; d.alarms.append(a) }
        let p = Planner.plan(d, now: at(4, 5, 0), calendar: cal)
        XCTAssertEqual(p, Planner.plan(d, now: at(4, 5, 30), calendar: cal))
        XCTAssertEqual(p.count, 10 + 3 * Planner.backups.count)
        XCTAssertEqual(Set(p.map(\.id)).count, p.count)
        var changed = d; changed.alarms[0].soundID = "chaos"
        XCTAssertNotEqual(Set(p.map(\.id)), Set(Planner.plan(changed, now: at(4, 5, 0), calendar: cal).map(\.id)))
    }

    func testSwapGivesMath() {
        var a = weekdayAlarm(); a.steps = [ObjectiveStep(.toilet)]
        var d = AppData(); d.alarms = [a]
        d.catchUp(now: at(4, 7, 1), calendar: cal)
        d.swapStep()
        XCTAssertEqual(d.session?.current?.kind, .math); XCTAssertEqual(d.session?.current?.amount, 10)
        _ = d.finishStep(now: at(4, 7, 5), calendar: cal)
        XCTAssertEqual(d.records.first?.swaps, 1)
        XCTAssertFalse(Award.fresh(d, calendar: cal).contains { $0.id == "math" })
    }
}

final class StatsTests: XCTestCase {
    var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/New_York")!; return c }()
    func rec(_ day: Int, _ h: Int, _ m: Int, _ r: WakeResult = .won, took: Double = 90, kinds: [ObjectiveKind] = [.math]) -> WakeRecord {
        let done = cal.date(from: DateComponents(year: 2027, month: 1, day: day, hour: h, minute: m))!
        return WakeRecord(key: "\(day)-\(h)-\(m)", alarmID: UUID(), firedAt: done.addingTimeInterval(-took),
                          doneAt: r == .missed ? nil : done, result: r, kinds: kinds)
    }

    func testStreakSkipsFreeDaysAndBreaksOnMiss() {
        let s = Stats.streaks([rec(1, 7, 0), rec(2, 7, 0), rec(3, 7, 0), rec(4, 7, 0, .missed), rec(5, 7, 0), rec(8, 7, 0)], calendar: cal)
        XCTAssertEqual(s.now, 2); XCTAssertEqual(s.best, 3)
    }

    func testSummary() {
        let s = Stats.summary([rec(1, 7, 0), rec(2, 7, 20), rec(3, 6, 40)], calendar: cal)
        XCTAssertEqual(s.average!, 420, accuracy: 0.1)
        XCTAssertEqual(s.earliest!, 400, accuracy: 0.1); XCTAssertEqual(s.latest!, 440, accuracy: 0.1)
        XCTAssertEqual(s.spread!, 16.3, accuracy: 0.1); XCTAssertEqual(s.response!, 90, accuracy: 0.01)
    }

    func testMidnightAverage() {
        let m = Stats.clockAverage([1430, 10])!
        XCTAssertLessThan(min(m, 1440 - m), 0.01)
        XCTAssertNil(Stats.clockAverage([]))
    }

    func testCompareRanges() {
        let now = cal.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 12))!
        let c = Stats.compare([rec(3, 9, 0), rec(8, 7, 0), rec(14, 7, 0)], days: 7, now: now, calendar: cal)
        XCTAssertEqual(c.now.count, 2); XCTAssertEqual(c.before.count, 1)
        XCTAssertEqual(Stats.compare([rec(3, 9, 0)], days: nil, now: now, calendar: cal).now.count, 1)
    }

    func testWords() {
        XCTAssertEqual(Stats.clock(0), "12:00 AM"); XCTAssertEqual(Stats.clock(578), "9:38 AM"); XCTAssertEqual(Stats.clock(1439.8), "12:00 AM")
        XCTAssertEqual(Stats.length(minutes: 484), "8h 4m"); XCTAssertEqual(Stats.length(seconds: 75), "1m 15s")
    }

    func testAwards() {
        var d = AppData(); d.records = [rec(1, 5, 30, took: 40, kinds: [.toilet, .math, .sky])]
        XCTAssertEqual(Set(Award.fresh(d, calendar: cal).map(\.id)), ["first", "early", "fast", "stack", "toilet", "math", "sky"])
        XCTAssertEqual(Set(Award.all.map(\.id)).count, Award.all.count)
    }
}

final class MissionTests: XCTestCase {
    func testMathAnswers() {
        var rng = SystemRandomNumberGenerator()
        for level in Difficulty.allCases {
            for _ in 0..<500 {
                let p = MathProblem.make(level, using: &rng)
                let tokens = p.text.replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "−", with: "-")
                XCTAssertEqual(eval(tokens), p.answer, p.text)
                XCTAssertGreaterThanOrEqual(p.answer, 0, p.text)
            }
        }
    }
    /// A tiny calculator, written separately so the generator is checked by something else.
    func eval(_ s: String) -> Int {
        if s.first == "(" {
            let parts = s.dropFirst().components(separatedBy: ") * ")
            let sum = parts[0].components(separatedBy: " + ").map { Int($0)! }.reduce(0, +)
            let rest = parts[1].components(separatedBy: " + ").map { Int($0)! }
            return sum * rest[0] + rest[1]
        }
        var total = 0, sign = 1
        for t in s.components(separatedBy: " ").split(whereSeparator: { $0 == "+" || $0 == "-" }).map({ $0.joined() }) {
            let v = t.components(separatedBy: "*").map { Int($0)! }.reduce(1, *)
            total += sign * v
            sign = s.contains("-") ? -1 : 1
        }
        return total
    }

    func testPhrase() {
        for p in Phrase.all { XCTAssertTrue(Phrase.matches(p, p)); XCTAssertFalse(Phrase.matches(p.lowercased(), p)) }
        XCTAssertTrue(Phrase.matches("I’m up ", "I'm up")); XCTAssertFalse(Phrase.matches("Im up", "I'm up"))
        XCTAssertEqual(Phrase.correctPrefix("Helo", "Hello"), 3)
        XCTAssertEqual(Phrase.target("Get up\n now "), "Get up now"); XCTAssertTrue(Phrase.all.contains(Phrase.target("  \n")))
    }

    func testPhotoJudge() {
        XCTAssertEqual(PhotoJudge.judge(.toilet, seen: ["toilet_seat": 0.8]), .yes)
        XCTAssertEqual(PhotoJudge.judge(.toilet, seen: ["toilet_seat": 0.6, "laptop": 0.7]), .screen)
        XCTAssertEqual(PhotoJudge.judge(.toilet, seen: ["sink": 0.9]), .no)
        XCTAssertEqual(PhotoJudge.judge(.sky, seen: [:]), .no)
    }

    // Stick figures.
    func pushUp(_ down: Bool) -> Pose {
        let s = BodyPoint(0.3, down ? 0.15 : 0.32)
        let e = down ? BodyPoint(0.42, 0.18) : BodyPoint(0.3, 0.19)
        return Pose([.lShoulder: s, .lElbow: e, .lWrist: BodyPoint(0.3, 0.05), .lHip: BodyPoint(0.6, s.y - 0.05)])
    }
    func squat(_ down: Bool) -> Pose {
        let hip = down ? 0.28 : 0.5
        return Pose([.lShoulder: BodyPoint(0.45, hip + 0.28), .rShoulder: BodyPoint(0.55, hip + 0.28), .lHip: BodyPoint(0.46, hip), .rHip: BodyPoint(0.54, hip),
                     .lKnee: BodyPoint(down ? 0.36 : 0.46, 0.27), .rKnee: BodyPoint(down ? 0.64 : 0.54, 0.27),
                     .lAnkle: BodyPoint(0.45, 0.05), .rAnkle: BodyPoint(0.55, 0.05)])
    }
    func jack(_ open: Bool) -> Pose {
        Pose([.lShoulder: BodyPoint(0.45, 0.75), .rShoulder: BodyPoint(0.55, 0.75), .lHip: BodyPoint(0.46, 0.5), .rHip: BodyPoint(0.54, 0.5),
              .lWrist: BodyPoint(open ? 0.4 : 0.42, open ? 1.0 : 0.48), .rWrist: BodyPoint(open ? 0.6 : 0.58, open ? 1.0 : 0.48),
              .lAnkle: BodyPoint(open ? 0.35 : 0.47, 0.05), .rAnkle: BodyPoint(open ? 0.65 : 0.53, 0.05)])
    }

    func count(_ kind: ObjectiveKind, _ make: (Bool) -> Pose, reps: Int) -> Int {
        var c = RepCounter(kind), t = 0.0
        for _ in 0..<reps {
            for down in [false, true] { for _ in 0..<6 { _ = c.add(make(down), at: t); t += 0.1 } }
        }
        for _ in 0..<6 { _ = c.add(make(false), at: t); t += 0.1 }
        return c.reps
    }

    func testRepsAreCounted() {
        XCTAssertEqual(count(.pushUps, pushUp, reps: 7), 7)
        XCTAssertEqual(count(.squats, squat, reps: 7), 7)
        XCTAssertEqual(count(.jumpingJacks, jack, reps: 7), 7)
    }

    func testCheatingIsNotCounted() {
        XCTAssertEqual(count(.pushUps, { _ in self.pushUp(false) }, reps: 5), 0, "holding still")
        XCTAssertEqual(count(.squats, { _ in self.squat(true) }, reps: 5), 0, "sitting")
        XCTAssertEqual(count(.jumpingJacks, { o in var p = self.jack(o); p.j[.lAnkle] = BodyPoint(0.47, 0.05); p.j[.rAnkle] = BodyPoint(0.53, 0.05); return p }, reps: 5), 0, "arms only")
        XCTAssertEqual(count(.pushUps, { d in var p = self.pushUp(d); p.j[.lHip] = BodyPoint(0.3, p.j[.lShoulder]!.y - 0.25); return p }, reps: 5), 0, "bending arms while sitting up")
        var c = RepCounter(.pushUps)
        for i in 0..<20 { _ = c.add(pushUp(i % 2 == 0), at: Double(i) * 0.1) }
        XCTAssertEqual(c.reps, 0, "flickering pictures")
    }

    func testRunNeedsTimeAndReps() {
        var run = ExerciseRun(.squats, need: 5), t = 0.0
        while run.counter.reps < 5 { _ = run.add(squat(Int(t * 2) % 2 == 1), at: t); t += 0.1 }
        XCTAssertFalse(run.finished(at: t), "five fast reps still need the 15 seconds")
        XCTAssertTrue(run.finished(at: t + 15))
        XCTAssertFalse(ExerciseRun(.squats, need: 5).finished(at: 100), "waiting does nothing")
    }

    func testDance() {
        var still = DanceMeter(), moving = DanceMeter()
        for i in 0..<100 {
            let t = Double(i) / 15
            _ = still.add(jack(false), at: t)
            var p = jack(false)
            let w = sin(t * 7) * 0.12
            for k in p.j.keys { p.j[k] = BodyPoint(p.j[k]!.x + w, p.j[k]!.y + w / 2) }
            _ = moving.add(p, at: t)
        }
        XCTAssertEqual(still.danced, 0); XCTAssertGreaterThan(moving.danced, 4)
    }
}

#if canImport(Vision)
import Vision

final class LabelTests: XCTestCase {
    /// Every photo objective must use names Apple's picture recognition really has.
    func testLabelsExist() throws {
        let known = Set(try VNClassifyImageRequest().supportedIdentifiers())
        print("KNOWN LABELS:", known.sorted().joined(separator: " "))
        let main: [PhotoTarget] = [.bed, .sky, .grass, .toilet]
        for t in main + HuntItem.all.map({ PhotoTarget.thing($0) }) {
            let ok = t.labels.filter(known.contains)
            print("LABELS", t.ask, "->", ok, "unknown:", t.labels.filter { !known.contains($0) })
            XCTAssertFalse(ok.isEmpty, "Nothing recognises: \(t.ask)")
        }
        XCTAssertFalse(known.isDisjoint(with: PhotoJudge.screens))
    }
}
#endif
