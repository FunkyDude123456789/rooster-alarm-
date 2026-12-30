import Foundation

// MARK: Objectives

enum ObjectiveGroup: String, Codable, CaseIterable {
    case mental = "Mental", exercise = "Exercise", outdoors = "Outdoors", routine = "Routine"
}

enum ObjectiveKind: String, Codable, CaseIterable, Identifiable {
    case hunt, jumpingJacks, math, bed, pushUps, mole, sky, squats, grass, toilet, phrase, dance, steps, barcode

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hunt: return "Scavenger Hunt"
        case .jumpingJacks: return "Jumping Jacks"
        case .math: return "Math Problems"
        case .bed: return "Make Your Bed"
        case .pushUps: return "Push-Ups"
        case .mole: return "Whack a Mole"
        case .sky: return "See the Sky"
        case .squats: return "Squats"
        case .grass: return "Feel the Grass"
        case .toilet: return "Toilet Scan"
        case .phrase: return "Type a Phrase"
        case .dance: return "Dance"
        case .steps: return "Walk It Off"
        case .barcode: return "Scan a Barcode"
        }
    }

    var blurb: String {
        switch self {
        case .hunt: return "Find a random thing at home and photograph it."
        case .jumpingJacks: return "15 seconds on camera. Real ones count."
        case .math: return "Solve a few problems. No guessing."
        case .bed: return "Photograph your bed once it is made."
        case .pushUps: return "15 seconds on camera. Real ones count."
        case .mole: return "Hit the mole before it hides."
        case .sky: return "Photograph the sky from a window or outside."
        case .squats: return "15 seconds on camera. Real ones count."
        case .grass: return "Go outside and photograph the grass."
        case .toilet: return "Get to the bathroom and photograph the toilet."
        case .phrase: return "Type it exactly, letter for letter."
        case .dance: return "Keep moving until the music lets you go."
        case .steps: return "Walk around until you reach the number."
        case .barcode: return "Scan the item you chose, wherever you keep it."
        }
    }

    var emoji: String {
        switch self {
        case .hunt: return "🔎"
        case .jumpingJacks: return "🤸"
        case .math: return "🧮"
        case .bed: return "🛏️"
        case .pushUps: return "💪"
        case .mole: return "🔨"
        case .sky: return "🌤️"
        case .squats: return "🦵"
        case .grass: return "🌱"
        case .toilet: return "🚽"
        case .phrase: return "⌨️"
        case .dance: return "🕺"
        case .steps: return "👟"
        case .barcode: return "🏷️"
        }
    }

    var group: ObjectiveGroup {
        switch self {
        case .math, .mole, .phrase: return .mental
        case .pushUps, .jumpingJacks, .squats, .dance, .steps: return .exercise
        case .sky, .grass: return .outdoors
        case .bed, .toilet, .hunt, .barcode: return .routine
        }
    }

    var needsCamera: Bool {
        switch self {
        case .math, .mole, .phrase, .steps: return false
        default: return true
        }
    }

    /// What `amount` means, and the choices offered.
    var amounts: [Int] {
        switch self {
        case .math: return [1, 3, 5, 10]
        case .pushUps: return [3, 5, 8, 12]
        case .squats: return [5, 8, 10, 12]
        case .jumpingJacks: return [8, 10, 12, 15]
        case .mole: return [10, 15, 20, 30]
        case .dance: return [20, 30, 45, 60]
        case .steps: return [20, 40, 60, 100]
        case .hunt: return [1, 2, 3]
        default: return []
        }
    }

    var amountLabel: String {
        switch self {
        case .math: return "Problems"
        case .pushUps, .squats, .jumpingJacks: return "Fewest reps"
        case .mole: return "Hits"
        case .dance: return "Seconds of dancing"
        case .steps: return "Steps"
        case .hunt: return "Things to find"
        default: return ""
        }
    }
}

enum Difficulty: String, Codable, CaseIterable { case easy = "Easy", medium = "Medium", hard = "Hard" }

struct ObjectiveStep: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: ObjectiveKind
    var difficulty: Difficulty = .medium
    var amount: Int
    /// The phrase to type. Empty means a random one.
    var phrase = ""
    /// The code saved for Scan a Barcode.
    var barcode = ""

    init(_ kind: ObjectiveKind, difficulty: Difficulty = .medium, amount: Int? = nil) {
        self.kind = kind
        self.difficulty = difficulty
        self.amount = amount ?? (kind.amounts.count > 1 ? kind.amounts[1] : kind.amounts.first ?? 1)
    }

    /// Used by "Can't do this one".
    static var standIn: ObjectiveStep { ObjectiveStep(.math, difficulty: .hard, amount: 10) }
}

// MARK: Alarms

struct AlarmItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var hour = 7
    var minute = 0
    var label = ""
    /// 1 = Sunday ... 7 = Saturday. Empty means it rings once.
    var weekdays: Set<Int> = []
    var enabled = true
    var steps: [ObjectiveStep] = [ObjectiveStep(.math)]
    var soundID = "daybreak"
    var followUp = false
    /// When a one-time alarm rings.
    var onceAt: Date?
    /// Rings before this moment never count, so switching an alarm on cannot create a missed morning.
    var armedAt = Date.distantPast

    var title: String { label.isEmpty ? "Wake up" : label }

    var repeatText: String {
        switch weekdays {
        case []: return "Once"
        case Set(1...7): return "Every day"
        case Set(2...6): return "Weekdays"
        case [1, 7]: return "Weekends"
        default:
            let names = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            return weekdays.sorted().map { names[$0] }.joined(separator: ", ")
        }
    }
}

// MARK: What happened

enum WakeResult: String, Codable {
    case won, missed
    /// Another alarm that rang while the user was already finishing one. Counts for nothing.
    case covered
}

struct WakeRecord: Codable, Equatable, Identifiable {
    var key: String
    var alarmID: UUID
    var firedAt: Date
    var doneAt: Date?
    var result: WakeResult
    var kinds: [ObjectiveKind] = []
    var swaps = 0

    var id: String { key }
    var response: TimeInterval? { doneAt.map { max(0, $0.timeIntervalSince(firedAt)) } }
}

/// The ring being worked on right now. Saved, so a force quit resumes at the same objective.
struct RingSession: Codable, Equatable {
    var key: String
    var alarmID: UUID
    var title: String
    var soundID: String
    var firedAt: Date
    var steps: [ObjectiveStep]
    var index = 0
    var swaps = 0
    var followUp: Bool
    /// The backup chain counts from here.
    var chainBase: Date
    /// A ring started with "Test ring". Never counted.
    var isTest = false

    var current: ObjectiveStep? { steps.indices.contains(index) ? steps[index] : nil }
}

/// "Are you still up?", ten minutes later.
struct FollowUp: Codable, Equatable {
    var key: String
    var alarmID: UUID
    var title: String
    var soundID: String
    var at: Date
    var steps: [ObjectiveStep]
}

struct AppSettings: Codable, Equatable {
    var onboarded = false
    var keepVolumeUp = true
    var pledgeName = ""
    var pledgeSignedAt: Date?
    var pledgeStrokes: [[[Double]]] = []
}

struct AppData: Codable, Equatable {
    var alarms: [AlarmItem] = []
    var records: [WakeRecord] = []
    var session: RingSession?
    var followUp: FollowUp?
    var test: TestRing?
    /// Missed mornings up to here are already written down.
    var checkedThrough: Date?
    var awards: [String: Date] = [:]
    var settings = AppSettings()
}

struct TestRing: Codable, Equatable {
    var alarmID: UUID
    var at: Date
}
