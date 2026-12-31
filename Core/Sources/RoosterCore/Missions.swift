import Foundation

// MARK: Math

struct MathProblem: Equatable {
    var text: String
    var answer: Int

    static func make<R: RandomNumberGenerator>(_ level: Difficulty, using rng: inout R) -> MathProblem {
        func n(_ r: ClosedRange<Int>) -> Int { Int.random(in: r, using: &rng) }
        switch level {
        case .easy:
            let a = n(6...39), b = n(5...29)
            if Bool.random(using: &rng) { return MathProblem(text: "\(a) + \(b)", answer: a + b) }
            return MathProblem(text: "\(max(a, b)) − \(min(a, b))", answer: abs(a - b))
        case .medium:
            let a = n(4...12), b = n(4...12), c = n(11...49)
            if Bool.random(using: &rng) { return MathProblem(text: "\(a) × \(b) + \(c)", answer: a * b + c) }
            // Built from the answer, so it can never be negative: the keypad has no minus.
            return MathProblem(text: "\(a * b + c) − \(a) × \(b)", answer: c)
        case .hard:
            let a = n(12...24), b = n(6...9), c = n(4...8), d = n(3...8)
            if Bool.random(using: &rng) { return MathProblem(text: "\(a) × \(b) − \(c) × \(d)", answer: a * b - c * d) }
            return MathProblem(text: "(\(a) + \(c)) × \(b) + \(a * d)", answer: (a + c) * b + a * d)
        }
    }
}

// MARK: Phrases

enum Phrase {
    static let all = [
        "The morning belongs to whoever gets up first.",
        "My feet are on the floor and they are staying there.",
        "I said seven, and I meant seven.",
        "Nobody ever regretted being on time.",
        "The bed will still be here tonight.",
        "Five more minutes is how I lost yesterday.",
        "Today starts now, not after one more snooze.",
        "I am awake, I am up, and I am moving.",
        "Small wins first: stand up, drink water, open the curtains.",
        "Future me is already grateful for this.",
    ]

    /// The user's own phrase made typeable, or a random one.
    static func target(_ own: String) -> String {
        let s = own.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return s.isEmpty ? all.randomElement()! : s
    }

    /// Exact, letter for letter. Only the curly marks the iPhone keyboard adds by itself are forgiven.
    static func matches(_ typed: String, _ target: String) -> Bool { clean(typed) == clean(target) }

    /// How many characters are right so far, counted from the start.
    static func correctPrefix(_ typed: String, _ target: String) -> Int {
        zip(clean(typed), clean(target)).prefix { $0 == $1 }.count
    }

    static func clean(_ s: String) -> String {
        var t = s
        for (a, b) in [("’", "'"), ("‘", "'"), ("“", "\""), ("”", "\""), ("…", "...")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        while t.last == " " { t.removeLast() }
        return t
    }
}

// MARK: Photos

enum PhotoTarget: Equatable {
    case bed, sky, grass, toilet, thing(HuntItem)

    var ask: String {
        switch self {
        case .bed: return "Take a photo of your made bed"
        case .sky: return "Take a photo of the sky"
        case .grass: return "Take a photo of the grass"
        case .toilet: return "Take a photo of your toilet"
        case .thing(let i): return "Find \(i.name) and take a photo"
        }
    }

    /// Names used by Apple's on-device picture recognition. One match is enough.
    var labels: [String] {
        switch self {
        case .bed: return ["bed", "bedding", "bedroom", "pillow"]
        case .sky: return ["sky", "blue_sky", "cloudy", "sunset_sunrise", "night_sky", "storm"]
        case .grass: return ["grass"]
        case .toilet: return ["toilet_seat"]
        case .thing(let i): return i.labels
        }
    }
}

struct HuntItem: Equatable, Codable {
    var name: String
    var labels: [String]

    static let all: [HuntItem] = [
        HuntItem(name: "a shoe", labels: ["shoes", "sneaker", "footwear", "boot", "sandal"]),
        HuntItem(name: "a book", labels: ["book"]),
        HuntItem(name: "a chair", labels: ["chair", "chair_other", "armchair", "folding_chair"]),
        HuntItem(name: "a spoon or fork", labels: ["spoon", "fork", "utensil", "tableware"]),
        HuntItem(name: "a mug or cup", labels: ["mug", "cup", "coffee", "drinking_glass"]),
        HuntItem(name: "a bottle", labels: ["bottle", "wine_bottle"]),
        HuntItem(name: "a clock or watch", labels: ["clock", "watch", "timepiece"]),
        HuntItem(name: "a houseplant", labels: ["decorative_plant", "plant", "foliage", "flower", "flower_arrangement"]),
        HuntItem(name: "a bag or backpack", labels: ["backpack", "bag", "purse", "luggage"]),
        HuntItem(name: "a lamp", labels: ["lamp", "light", "chandelier"]),
        HuntItem(name: "a sink", labels: ["kitchen_sink", "washbasin", "kitchen_faucet", "bathroom_faucet"]),
        HuntItem(name: "the fridge", labels: ["refrigerator"]),
        HuntItem(name: "an oven or microwave", labels: ["oven", "kitchen_oven", "microwave", "stove", "toaster_oven"]),
        HuntItem(name: "an umbrella", labels: ["umbrella"]),
        HuntItem(name: "scissors", labels: ["scissors"]),
        HuntItem(name: "a piece of fruit", labels: ["fruit", "apple", "banana", "oranges", "citrus_fruit", "lemon"]),
        HuntItem(name: "a ball", labels: ["ball", "basketball", "baseball", "volleyball", "golf_ball"]),
        HuntItem(name: "a bowl or plate", labels: ["bowl", "plate", "tableware"]),
        HuntItem(name: "a hat or cap", labels: ["hat", "baseball_hat", "headgear"]),
        HuntItem(name: "the stairs or a door", labels: ["stairs", "door"]),
    ]
}

enum PhotoVerdict: Equatable {
    case yes, screen, no

    var message: String {
        switch self {
        case .yes: return "Got it!"
        case .screen: return "That looks like a photo of a screen. The real one, please."
        case .no: return "I can't see it in this photo. Get closer and try again."
        }
    }
}

enum PhotoJudge {
    static let screens = ["computer_monitor", "laptop", "television", "screenshot", "computer", "phone",
                          "consumer_electronics"]
    static let need: Float = 0.30
    static let screenLimit: Float = 0.55

    static func judge(_ target: PhotoTarget, seen: [String: Float]) -> PhotoVerdict {
        let best = target.labels.compactMap { seen[$0] }.max() ?? 0
        let screen = screens.compactMap { seen[$0] }.max() ?? 0
        if screen >= screenLimit && screen > best * 0.8 { return .screen }
        return best >= need ? .yes : .no
    }
}

// MARK: Body tracking

enum Joint: String, CaseIterable {
    case nose, lShoulder, rShoulder, lElbow, rElbow, lWrist, rWrist, lHip, rHip, lKnee, rKnee, lAnkle, rAnkle
}

struct BodyPoint: Equatable {
    var x: Double, y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    func distance(_ o: BodyPoint) -> Double { ((x - o.x) * (x - o.x) + (y - o.y) * (y - o.y)).squareRoot() }
}

/// Where the body is in one camera picture. y points up. x and y use the same scale.
struct Pose {
    var j: [Joint: BodyPoint]
    init(_ j: [Joint: BodyPoint]) { self.j = j }

    func mid(_ a: Joint, _ b: Joint) -> BodyPoint? {
        switch (j[a], j[b]) {
        case let (p?, q?): return BodyPoint((p.x + q.x) / 2, (p.y + q.y) / 2)
        case let (p?, nil), let (nil, p?): return p
        default: return nil
        }
    }

    func angle(_ a: Joint, _ b: Joint, _ c: Joint) -> Double? {
        guard let p = j[a], let q = j[b], let r = j[c] else { return nil }
        let u = BodyPoint(p.x - q.x, p.y - q.y), v = BodyPoint(r.x - q.x, r.y - q.y)
        let len = (u.x * u.x + u.y * u.y).squareRoot() * (v.x * v.x + v.y * v.y).squareRoot()
        guard len > 1e-9 else { return nil }
        return acos(max(-1, min(1, (u.x * v.x + u.y * v.y) / len))) * 180 / .pi
    }

    /// The straighter of two sides hides the working one, so take the average of what is visible.
    func pair(_ l: Double?, _ r: Double?) -> Double? {
        switch (l, r) {
        case let (a?, b?): return (a + b) / 2
        case let (a?, nil), let (nil, a?): return a
        default: return nil
        }
    }

    var elbow: Double? { pair(angle(.lShoulder, .lElbow, .lWrist), angle(.rShoulder, .rElbow, .rWrist)) }
    var knee: Double? { pair(angle(.lHip, .lKnee, .lAnkle), angle(.rHip, .rKnee, .rAnkle)) }

    var torso: Double? {
        guard let s = mid(.lShoulder, .rShoulder), let h = mid(.lHip, .rHip) else { return nil }
        let d = s.distance(h)
        return d > 0.01 ? d : nil
    }

    /// True when the chest is clearly above the hips, so this is somebody standing or sitting.
    var upright: Bool? {
        guard let s = mid(.lShoulder, .rShoulder), let h = mid(.lHip, .rHip), let t = torso else { return nil }
        return (s.y - h.y) / t > 0.75
    }
}

/// Counts real repetitions from poses. A rep is all the way down and all the way back up.
struct RepCounter {
    enum Phase { case unknown, top, bottom }
    let kind: ObjectiveKind
    private(set) var reps = 0
    private(set) var phase = Phase.unknown
    private(set) var hint = ""
    private var lastRep = -Double.infinity
    private var streak = 0
    private var candidate = Phase.unknown

    init(_ kind: ObjectiveKind) { self.kind = kind }

    /// Returns true when this picture completes a rep.
    mutating func add(_ pose: Pose?, at time: Double) -> Bool {
        guard let pose, let seen = read(pose) else {
            if pose == nil { hint = "I can't see you. Step back a little." }
            return false
        }
        guard seen != .unknown else { return false }
        // The same position twice in a row, so one bad picture cannot count.
        streak = seen == candidate ? streak + 1 : 1
        candidate = seen
        guard streak >= 2, seen != phase else { return false }
        let was = phase
        phase = seen
        guard was == .bottom, seen == .top, time - lastRep > 0.35 else { return false }
        lastRep = time
        reps += 1
        return true
    }

    /// nil means a needed body part is not visible.
    private mutating func read(_ p: Pose) -> Phase? {
        switch kind {
        case .pushUps:
            guard let e = p.elbow else { hint = "Show me your arms."; return nil }
            if p.upright == true { hint = "Get down on the floor."; return .unknown }
            hint = ""
            return e < 105 ? .bottom : e > 148 ? .top : .unknown

        case .squats:
            guard let s = p.mid(.lShoulder, .rShoulder), let h = p.mid(.lHip, .rHip),
                  let a = p.mid(.lAnkle, .rAnkle), let t = p.torso else {
                hint = "I need to see you from head to feet."; return nil
            }
            guard s.y > h.y, p.upright == true || (s.y - h.y) / t > 0.4 else { hint = "Stand up first."; return .unknown }
            hint = ""
            let legs = (h.y - a.y) / t
            let bend = p.knee ?? 180
            if legs < 1.05 || bend < 110 { return .bottom }
            return legs > 1.3 && bend > 150 ? .top : .unknown

        case .jumpingJacks:
            guard let ls = p.j[.lShoulder], let rs = p.j[.rShoulder], let lw = p.j[.lWrist], let rw = p.j[.rWrist],
                  let la = p.j[.lAnkle], let ra = p.j[.rAnkle], let t = p.torso else {
                hint = "I need to see your hands and feet."; return nil
            }
            hint = ""
            let up = lw.y > ls.y && rw.y > rs.y
            let down = lw.y < ls.y - t * 0.5 && rw.y < rs.y - t * 0.5
            let feet = abs(la.x - ra.x) / t
            // Open counts as the far end, closed as the finish.
            if up && feet > 0.75 { return .bottom }
            return down && feet < 0.6 ? .top : .unknown

        default: return .unknown
        }
    }
}

/// 15 seconds of exercise, and enough reps. The clock starts with the first rep.
struct ExerciseRun {
    static let length = 15.0
    var counter: RepCounter
    let need: Int
    private(set) var startedAt: Double?

    init(_ kind: ObjectiveKind, need: Int) { counter = RepCounter(kind); self.need = need }

    mutating func add(_ pose: Pose?, at time: Double) -> Bool {
        let hit = counter.add(pose, at: time)
        if hit && startedAt == nil { startedAt = time }
        return hit
    }

    func left(at time: Double) -> Double { startedAt.map { max(0, Self.length - (time - $0)) } ?? Self.length }
    func finished(at time: Double) -> Bool { startedAt != nil && left(at: time) <= 0 && counter.reps >= need }
}

/// Adds up the time spent really moving.
struct DanceMeter {
    private(set) var danced = 0.0
    private(set) var energy = 0.0
    private var last: (Pose, Double)?
    static let enough = 0.55

    /// Returns true while the dancing is good enough.
    mutating func add(_ pose: Pose?, at time: Double) -> Bool {
        guard let pose else { energy *= 0.8; last = nil; return false }
        defer { last = (pose, time) }
        guard let (old, then) = last, time > then, time - then < 0.5, let size = pose.torso ?? old.torso else { return false }
        let moves = pose.j.compactMap { joint, p in old.j[joint].map { p.distance($0) } }
        guard moves.count >= 4 else { return false }
        // Average speed of the body, in body lengths a second.
        let speed = moves.reduce(0, +) / Double(moves.count) / size / (time - then)
        energy += (min(speed, 4) - energy) * min(1, (time - then) * 3)
        let ok = energy >= Self.enough
        if ok { danced += time - then }
        return ok
    }
}
