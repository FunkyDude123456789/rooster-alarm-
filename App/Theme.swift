import SwiftUI

enum Theme {
    static let accent = Color(hex: 0xE4572E)
    static let gold = Color(hex: 0xF6B73C)
    static let ink = Color(hex: 0x22252B)
    static let soft = Color(hex: 0x767B85)
    static let good = Color(hex: 0x1F8A5B)
    static let dawn = LinearGradient(colors: [Color(hex: 0xFFF3DC), Color(hex: 0xFFFBF5), Color(hex: 0xEAF1FB)],
                                     startPoint: .top, endPoint: .bottom)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.07), radius: 12, y: 4)
    }
}

struct BigButton: ButtonStyle {
    var color = Theme.ink
    @Environment(\.isEnabled) private var on
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(color.opacity(on ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct Chip: View {
    var icon: String
    var text: String
    var body: some View {
        Label(text, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Color(hex: 0xF4F4F6), in: Capsule())
    }
}

extension AlarmItem {
    var date: Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }
    var timeText: String { date.formatted(date: .omitted, time: .shortened) }
    var stepsText: String {
        guard let first = steps.first else { return "Math Problems" }
        return first.kind.title + (steps.count > 1 ? " +\(steps.count - 1)" : "")
    }
}
