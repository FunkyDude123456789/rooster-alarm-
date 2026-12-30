// Made by tools/make_sounds.py. Change it there.

struct AlarmSound: Identifiable, Equatable {
    let id: String, name: String, group: String, color: UInt32
    var file: String { id + ".caf" }

    static func named(_ id: String) -> AlarmSound { all.first { $0.id == id } ?? all[0] }
    static let groups = ["Classic", "Aggressive", "Gentle", "Upbeat", "Sci-Fi", "Odd Ones"]

    static let all: [AlarmSound] = [
        AlarmSound(id: "standard", name: "Standard", group: "Classic", color: 0x6B7785),
        AlarmSound(id: "twinbell", name: "Twin Bell", group: "Classic", color: 0xB07A45),
        AlarmSound(id: "oldphone", name: "Old Telephone", group: "Classic", color: 0x8D6E63),
        AlarmSound(id: "quartz", name: "Quartz", group: "Classic", color: 0x546E7A),
        AlarmSound(id: "digital", name: "Digital", group: "Classic", color: 0x455A64),
        AlarmSound(id: "cuckoo", name: "Cuckoo", group: "Classic", color: 0x7CB342),
        AlarmSound(id: "mantel", name: "Mantel Clock", group: "Classic", color: 0xA1887F),
        AlarmSound(id: "kitchen", name: "Kitchen Timer", group: "Classic", color: 0xFF8A65),
        AlarmSound(id: "school", name: "School Bell", group: "Classic", color: 0xFBC02D),
        AlarmSound(id: "doorbell", name: "Doorbell", group: "Classic", color: 0x90A4AE),
        AlarmSound(id: "rooster", name: "Rooster", group: "Classic", color: 0xE4572E),
        AlarmSound(id: "klaxon", name: "Klaxon", group: "Aggressive", color: 0xFF5722),
        AlarmSound(id: "chaos", name: "Chaos", group: "Aggressive", color: 0xE91E63),
        AlarmSound(id: "redalert", name: "Red Alert", group: "Aggressive", color: 0xF44336),
        AlarmSound(id: "barracks", name: "Barracks", group: "Aggressive", color: 0x7A8B46),
        AlarmSound(id: "evacuate", name: "Evacuate", group: "Aggressive", color: 0xD32F2F),
        AlarmSound(id: "policecar", name: "Pull Over", group: "Aggressive", color: 0x3F51B5),
        AlarmSound(id: "ambulance", name: "Two Tone", group: "Aggressive", color: 0x1E88E5),
        AlarmSound(id: "jackhammer", name: "Jackhammer", group: "Aggressive", color: 0x795548),
        AlarmSound(id: "trucker", name: "Truck Horn", group: "Aggressive", color: 0x5D4037),
        AlarmSound(id: "reactor", name: "Reactor", group: "Aggressive", color: 0xFFB300),
        AlarmSound(id: "geiger", name: "Geiger", group: "Aggressive", color: 0x9E9D24),
        AlarmSound(id: "smoke", name: "Smoke Detector", group: "Aggressive", color: 0xBDBDBD),
        AlarmSound(id: "buzzer", name: "Buzzer", group: "Aggressive", color: 0xC62828),
        AlarmSound(id: "shred", name: "Shred", group: "Aggressive", color: 0xAD1457),
        AlarmSound(id: "overtime", name: "Overtime", group: "Aggressive", color: 0xEF6C00),
        AlarmSound(id: "panic", name: "Panic Button", group: "Aggressive", color: 0xFF1744),
        AlarmSound(id: "daybreak", name: "Daybreak", group: "Gentle", color: 0xF6B73C),
        AlarmSound(id: "dew", name: "Dew", group: "Gentle", color: 0x80CBC4),
        AlarmSound(id: "harbour", name: "Harbour", group: "Gentle", color: 0x4FC3F7),
        AlarmSound(id: "birds", name: "Hedgerow", group: "Gentle", color: 0x8BC34A),
        AlarmSound(id: "lullaby", name: "Reverse Lullaby", group: "Gentle", color: 0xCE93D8),
        AlarmSound(id: "linen", name: "Linen", group: "Gentle", color: 0xD7CCC8),
        AlarmSound(id: "windchime", name: "Wind Chime", group: "Gentle", color: 0xB2DFDB),
        AlarmSound(id: "slowsun", name: "Slow Sun", group: "Gentle", color: 0xFFD54F),
        AlarmSound(id: "porcelain", name: "Porcelain", group: "Gentle", color: 0xECEFF1),
        AlarmSound(id: "goodfoot", name: "Good Foot", group: "Upbeat", color: 0xFF7043),
        AlarmSound(id: "poolside", name: "Poolside", group: "Upbeat", color: 0x26C6DA),
        AlarmSound(id: "arcade", name: "Arcade", group: "Upbeat", color: 0x7E57C2),
        AlarmSound(id: "marching", name: "Marching Band", group: "Upbeat", color: 0xEF5350),
        AlarmSound(id: "skipping", name: "Skipping", group: "Upbeat", color: 0xFFCA28),
        AlarmSound(id: "bigday", name: "Big Day", group: "Upbeat", color: 0xFFA726),
        AlarmSound(id: "bubblegum", name: "Bubblegum", group: "Upbeat", color: 0xF48FB1),
        AlarmSound(id: "engine", name: "Warm Up", group: "Upbeat", color: 0xFF8F00),
        AlarmSound(id: "tambourine", name: "Tambourine", group: "Upbeat", color: 0xC0CA33),
        AlarmSound(id: "orbit", name: "Orbit", group: "Sci-Fi", color: 0x00ACC1),
        AlarmSound(id: "scanner", name: "Scanner", group: "Sci-Fi", color: 0x26A69A),
        AlarmSound(id: "teleport", name: "Teleport", group: "Sci-Fi", color: 0x5C6BC0),
        AlarmSound(id: "robot", name: "Robot Butler", group: "Sci-Fi", color: 0x78909C),
        AlarmSound(id: "cryopod", name: "Cryo Pod", group: "Sci-Fi", color: 0x4DD0E1),
        AlarmSound(id: "hyperdrive", name: "Hyperdrive", group: "Sci-Fi", color: 0x3949AB),
        AlarmSound(id: "satellite", name: "Satellite", group: "Sci-Fi", color: 0x9FA8DA),
        AlarmSound(id: "typist", name: "Night Typist", group: "Odd Ones", color: 0xA1887F),
        AlarmSound(id: "drip", name: "Leaky Tap", group: "Odd Ones", color: 0x4DB6AC),
        AlarmSound(id: "carnival", name: "Wonky Carnival", group: "Odd Ones", color: 0xBA68C8),
        AlarmSound(id: "microwave", name: "Microwave", group: "Odd Ones", color: 0x9E9E9E),
    ]
}

struct DanceTrack: Identifiable, Equatable {
    let id: String, name: String
    var file: String { id + ".caf" }
    static let all: [DanceTrack] = [
        DanceTrack(id: "floorfiller", name: "Floor Filler"),
        DanceTrack(id: "kitchendisco", name: "Kitchen Disco"),
        DanceTrack(id: "robotshuffle", name: "Robot Shuffle"),
        DanceTrack(id: "sunnyside", name: "Sunny Side"),
    ]
}
