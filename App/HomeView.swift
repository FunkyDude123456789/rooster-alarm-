import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: Store
    let openAlarms: () -> Void
    @State private var page: Page? = Demo.page
    @State private var editing: AlarmItem?

    enum Page: String, Identifiable { case history, awards, pledge; var id: String { rawValue } }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Text("Rooster").font(.largeTitle.bold())
                    Spacer()
                    Label("\(Stats.streaks(store.data.records).now)", systemImage: "flame.fill")
                        .font(.title2.bold()).foregroundStyle(Theme.accent)
                        .accessibilityLabel("Streak: \(Stats.streaks(store.data.records).now) mornings")
                }
                WeekStrip()
                nextCard
                HStack(spacing: 12) {
                    tile("History", "clock", .history)
                    tile("Awards", "trophy", .awards)
                    tile("My Pledge", "signature", .pledge)
                }
                if let p = store.problem { Card { Label(p, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.accent) } }
                if !store.allowed && !Demo.on {
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Alarms are not allowed yet", systemImage: "bell.slash.fill").font(.headline)
                            Text("Nothing will ring until you allow it.").foregroundStyle(Theme.soft)
                            Button("Fix it") {
                                Task {
                                    if await !store.askPermission(), let u = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(u) }
                                }
                            }.buttonStyle(BigButton(color: Theme.accent))
                        }
                    }
                }
            }.padding(18)
        }
        .background(Theme.dawn.ignoresSafeArea())
        .sheet(item: $page) { p in
            NavigationStack {
                switch p {
                case .history: HistoryView()
                case .awards: AwardsView()
                case .pledge: PledgeView()
                }
            }
        }
        .sheet(item: $editing) { AlarmEditor(alarm: $0) }
        .onChange(of: store.mustShow) { _, on in if on { page = nil; editing = nil } }
    }

    @ViewBuilder private var nextCard: some View {
        if let (alarm, fire) = store.next {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Next Alarm").font(.headline).foregroundStyle(Theme.soft)
                        Spacer()
                        Toggle("Alarm on", isOn: Binding(get: { alarm.enabled }, set: { store.setOn(alarm.id, $0) })).labelsHidden().tint(Theme.gold)
                    }
                    Text(alarm.timeText).font(.system(size: 60, weight: .bold, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1)
                        .frame(maxWidth: .infinity)
                    HStack {
                        Text(fire.formatted(.dateTime.weekday(.wide))).font(.headline)
                        Spacer()
                        Text("Rings in \(Stats.length(minutes: max(1, fire.timeIntervalSince(store.now) / 60)))")
                    }.foregroundStyle(Theme.soft)
                    HStack {
                        Chip(icon: "target", text: alarm.stepsText)
                        Chip(icon: "speaker.wave.2.fill", text: AlarmSound.named(alarm.soundID).name)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { editing = alarm }
        } else {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text("No alarm set").font(.title2.bold())
                    Text("Pick a time and what you have to do to stop it.").foregroundStyle(Theme.soft)
                    Button("Set an alarm", action: openAlarms).buttonStyle(BigButton(color: Theme.accent))
                }
            }
        }
    }

    private func tile(_ name: String, _ icon: String, _ p: Page) -> some View {
        Button { page = p } label: {
            VStack(spacing: 8) { Image(systemName: icon).font(.title2); Text(name).font(.subheadline.weight(.semibold)) }
                .foregroundStyle(Theme.ink).frame(maxWidth: .infinity, minHeight: 84)
                .background(.white, in: RoundedRectangle(cornerRadius: 20)).shadow(color: .black.opacity(0.06), radius: 8, y: 3)
        }
    }
}

struct WeekStrip: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: store.now)
        let first = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let states = Stats.days(store.data.records)
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { i in
                let day = cal.date(byAdding: .day, value: i, to: first)!
                let state = states[cal.startOfDay(for: day)] ?? .none
                VStack(spacing: 5) {
                    Text(day.formatted(.dateTime.weekday(.narrow))).font(.caption.weight(.semibold)).foregroundStyle(Theme.soft)
                    Image(systemName: state == .won ? "sun.max.fill" : state == .missed ? "moon.zzz.fill" : "circle.fill")
                        .foregroundStyle(state == .won ? Theme.gold : state == .missed ? Theme.soft : Theme.ink.opacity(0.08)).frame(height: 22)
                    Text(day.formatted(.dateTime.day())).font(.caption.weight(day == today ? .bold : .regular))
                }
                .frame(maxWidth: .infinity).padding(.vertical, 8)
                .overlay { if day == today { RoundedRectangle(cornerRadius: 14).stroke(Theme.ink, lineWidth: 2) } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))): \(state == .won ? "won" : state == .missed ? "missed" : "nothing")")
            }
        }
        .padding(8).background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 22))
    }
}

struct HistoryView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var month = Date()

    var body: some View {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .month, for: month)!.start
        let count = cal.range(of: .day, in: .month, for: month)!.count
        let blank = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        let states = Stats.days(store.data.records)
        let streak = Stats.streaks(store.data.records)
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 12) {
                    Card { VStack(alignment: .leading) { Text("\(streak.now)").font(.largeTitle.bold()); Text("Current streak").foregroundStyle(Theme.soft) } }
                    Card { VStack(alignment: .leading) { Text("\(streak.best)").font(.largeTitle.bold()); Text("Best streak").foregroundStyle(Theme.soft) } }
                }
                Card {
                    VStack(spacing: 14) {
                        HStack {
                            Button { month = cal.date(byAdding: .month, value: -1, to: start)! } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Month before")
                            Spacer()
                            Text(start.formatted(.dateTime.month(.wide).year())).font(.headline)
                            Spacer()
                            Button { month = cal.date(byAdding: .month, value: 1, to: start)! } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Month after")
                        }
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                            ForEach(0..<(blank + count), id: \.self) { i in
                                if i < blank { Color.clear.frame(height: 38) } else {
                                    let day = cal.date(byAdding: .day, value: i - blank, to: start)!
                                    let s = states[cal.startOfDay(for: day)] ?? .none
                                    Text("\(i - blank + 1)").font(.subheadline.weight(.semibold))
                                        .foregroundStyle(s == .won ? .white : Theme.ink)
                                        .frame(maxWidth: .infinity, minHeight: 38)
                                        .background(s == .won ? Theme.good : s == .missed ? Theme.accent.opacity(0.25) : Color(hex: 0xF4F4F6), in: RoundedRectangle(cornerRadius: 10))
                                        .accessibilityLabel("\(i - blank + 1): \(s == .won ? "won" : s == .missed ? "missed" : "no alarm")")
                                }
                            }
                        }
                    }
                }
                ForEach(store.data.records.filter { $0.result != .covered }.sorted { $0.firedAt > $1.firedAt }.prefix(60)) { r in
                    Card(padding: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(r.firedAt.formatted(.dateTime.weekday(.wide).day().month())).font(.headline)
                                Text(r.kinds.map(\.title).joined(separator: ", ")).font(.subheadline).foregroundStyle(Theme.soft)
                            }
                            Spacer()
                            Text(r.result == .won ? "Up in \(Stats.length(seconds: r.response ?? 0))" : "Missed")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(r.result == .won ? Theme.good : Theme.accent)
                        }
                    }
                }
            }.padding(18)
        }
        .background(Theme.dawn.ignoresSafeArea()).navigationTitle("History")
        .toolbar { Button("Done") { dismiss() } }
    }
}

struct Medal: View {
    let award: Award
    let won: Bool
    var size: CGFloat = 84
    var body: some View {
        ZStack {
            Circle().fill(won ? Theme.accent : Color(hex: 0xD9DBE0))
            Circle().fill(won ? Color(hex: 0xFFE7B8) : Color(hex: 0xEEEFF2)).padding(size * 0.08)
            Text(award.emoji).font(.system(size: size * 0.45)).grayscale(won ? 0 : 1).opacity(won ? 1 : 0.35)
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct AwardsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
                ForEach(Award.all) { a in
                    let (have, need) = a.progress(store.data, .current)
                    let won = store.data.awards[a.id] != nil
                    Card(padding: 14) {
                        VStack(spacing: 8) {
                            Medal(award: a, won: won)
                            Text(a.title).font(.headline)
                            Text(a.detail).font(.caption).foregroundStyle(Theme.soft).frame(minHeight: 32, alignment: .top)
                            if won { Text("Won").font(.caption.bold()).foregroundStyle(Theme.good) }
                            else { ProgressView(value: Double(min(have, need)), total: Double(need)).accessibilityLabel("\(have) of \(need)") }
                        }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    }
                }
            }.padding(18)
        }
        .background(Theme.dawn.ignoresSafeArea()).navigationTitle("Awards")
        .toolbar { Button("Done") { dismiss() } }
    }
}

struct PledgeView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var strokes: [[[Double]]] = []
    @State private var line: [[Double]] = []

    var body: some View {
        let signed = store.data.settings.pledgeSignedAt
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Card {
                    Text("When my alarm rings, I get up. I don't bargain with it, and I don't go back to bed. Morning me keeps the promises evening me makes.")
                        .font(.title3.weight(.semibold)).lineSpacing(4)
                }
                if let signed {
                    Text("Signed by \(store.data.settings.pledgeName) on \(signed.formatted(date: .long, time: .omitted))").foregroundStyle(Theme.soft)
                } else {
                    TextField("Your name", text: $name).font(.title3).padding().background(.white, in: RoundedRectangle(cornerRadius: 16))
                    Text("Sign with your finger").font(.headline)
                }
                Canvas { g, _ in
                    for s in (signed == nil ? strokes + [line] : store.data.settings.pledgeStrokes) where s.count > 1 {
                        var p = Path()
                        p.move(to: CGPoint(x: s[0][0], y: s[0][1]))
                        for q in s.dropFirst() { p.addLine(to: CGPoint(x: q[0], y: q[1])) }
                        g.stroke(p, with: .color(Theme.ink), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    }
                }
                .frame(height: 190).background(.white, in: RoundedRectangle(cornerRadius: 18))
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { line.append([Double($0.location.x), Double($0.location.y)]) }
                    .onEnded { _ in strokes.append(line); line = [] }, including: signed == nil ? .all : .none)
                .accessibilityLabel("Signature")
                if signed == nil {
                    HStack {
                        Button("Clear") { strokes = [] }.buttonStyle(BigButton(color: Theme.soft))
                        Button("I promise") {
                            store.change { d in
                                d.settings.pledgeName = name.trimmingCharacters(in: .whitespaces)
                                d.settings.pledgeStrokes = strokes
                                d.settings.pledgeSignedAt = Date()
                            }
                            store.handOutAwards()
                        }.buttonStyle(BigButton(color: Theme.accent)).disabled(strokes.isEmpty || name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } else {
                    Button("Sign it again") { store.change { $0.settings.pledgeSignedAt = nil }; strokes = [] }.foregroundStyle(Theme.soft)
                }
            }.padding(18)
        }
        .scrollDisabled(!line.isEmpty)
        .background(Theme.dawn.ignoresSafeArea()).navigationTitle("My Pledge")
        .toolbar { Button("Done") { dismiss() } }
    }
}
