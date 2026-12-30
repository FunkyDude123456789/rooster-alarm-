import SwiftUI

struct AlarmsView: View {
    @EnvironmentObject var store: Store
    @State private var editing: AlarmItem? = Demo.editor

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if store.data.alarms.isEmpty {
                        Card { Text("No alarms yet. Tap + to set your first one.").foregroundStyle(Theme.soft) }
                    }
                    ForEach(store.data.alarms) { a in
                        Card {
                            HStack {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(a.timeText).font(.system(size: 38, weight: .bold, design: .rounded)).foregroundStyle(a.enabled ? Theme.ink : Theme.soft)
                                    Text("\(a.title) · \(a.repeatText)").font(.subheadline).foregroundStyle(Theme.soft)
                                    HStack(spacing: 6) { ForEach(a.steps) { Text($0.kind.emoji).accessibilityLabel($0.kind.title) } }
                                }
                                Spacer()
                                Toggle("On", isOn: Binding(get: { a.enabled }, set: { store.setOn(a.id, $0) })).labelsHidden().tint(Theme.gold)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { editing = a }
                        .contextMenu {
                            Button("Ring in 15 seconds", systemImage: "bell.and.waves.left.and.right") { store.testRing(a.id) }
                            Button("Delete", systemImage: "trash", role: .destructive) { store.delete(a.id) }
                        }
                    }
                }.padding(18)
            }
            .background(Theme.dawn.ignoresSafeArea())
            .navigationTitle("Alarms")
            .toolbar { Button { editing = AlarmItem() } label: { Image(systemName: "plus") }.accessibilityLabel("New alarm") }
            .sheet(item: $editing) { AlarmEditor(alarm: $0) }
            .onChange(of: store.mustShow) { _, on in if on { editing = nil } }
        }
    }
}

struct AlarmEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var alarm: AlarmItem
    @State private var time: Date
    @State private var adding = false
    @State private var askDelete = false

    init(alarm: AlarmItem) {
        _alarm = State(initialValue: alarm)
        _time = State(initialValue: alarm.date)
    }

    private var exists: Bool { store.data.alarms.contains { $0.id == alarm.id } }
    private var edited: AlarmItem {
        var a = alarm
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        a.hour = c.hour ?? 7
        a.minute = c.minute ?? 0
        a.label = a.label.trimmingCharacters(in: .whitespaces)
        a.enabled = true
        return a
    }

    var body: some View {
        NavigationStack {
            Form {
                Section { DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute).datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity) }
                Section("Repeat") {
                    HStack(spacing: 6) {
                        ForEach(1...7, id: \.self) { d in
                            let on = alarm.weekdays.contains(d)
                            Button { if on { alarm.weekdays.remove(d) } else { alarm.weekdays.insert(d) } } label: {
                                Text(Calendar.current.veryShortWeekdaySymbols[d - 1]).font(.headline).foregroundStyle(on ? .white : Theme.ink)
                                    .frame(maxWidth: .infinity, minHeight: 44).background(on ? Theme.accent : Color(hex: 0xEDEEF1), in: Circle())
                            }.buttonStyle(.plain)
                            .accessibilityLabel(Calendar.current.weekdaySymbols[d - 1]).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    Text(alarm.weekdays.isEmpty ? "Rings once." : alarm.repeatText).foregroundStyle(Theme.soft)
                }
                Section {
                    ForEach($alarm.steps) { $step in
                        NavigationLink { StepEditor(step: $step) } label: {
                            HStack { Text(step.kind.emoji); Text(step.kind.title); Spacer(); Text(detail(step)).foregroundStyle(Theme.soft) }
                        }
                    }
                    .onDelete { alarm.steps.remove(atOffsets: $0) }
                    .onMove { alarm.steps.move(fromOffsets: $0, toOffset: $1) }
                    Button("Add an objective", systemImage: "plus") { adding = true }
                } header: { Text("Objectives") } footer: {
                    Text(alarm.steps.isEmpty ? "Add at least one." : alarm.steps.count > 1 ? "All of them, in this order." : "This is the only way to stop it.")
                }
                Section {
                    NavigationLink { SoundPicker(choice: $alarm.soundID) } label: { LabeledContent("Sound", value: AlarmSound.named(alarm.soundID).name) }
                    TextField("Name (optional)", text: $alarm.label)
                    Toggle("Check on me 10 minutes later", isOn: $alarm.followUp)
                }
                if exists {
                    Section {
                        Button("Ring in 15 seconds to test it") { store.put(edited); store.testRing(alarm.id); dismiss() }
                        Button("Delete alarm", role: .destructive) { askDelete = true }
                    }
                }
            }
            .navigationTitle(exists ? "Edit Alarm" : "New Alarm").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { store.put(edited); dismiss() }.disabled(alarm.steps.isEmpty)
                }
            }
            .sheet(isPresented: $adding) { ObjectivePicker { alarm.steps.append(ObjectiveStep($0)) } }
            .confirmationDialog("Delete this alarm?", isPresented: $askDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.delete(alarm.id); dismiss() }
            }
        }
    }

    private func detail(_ s: ObjectiveStep) -> String {
        switch s.kind {
        case .math: return "\(s.amount) · \(s.difficulty.rawValue)"
        case .bed: return Eyes.hasBed ? "" : "Needs a photo"
        case .barcode: return s.barcode.isEmpty ? "Not scanned" : "Saved"
        case .phrase: return s.phrase.isEmpty ? "Random" : "Yours"
        case .dance: return "\(s.amount)s"
        default: return s.kind.amounts.isEmpty ? "" : "\(s.amount)"
        }
    }
}

struct StepEditor: View {
    @Binding var step: ObjectiveStep
    @State private var trying = false
    @State private var scanning = false
    @State private var bed = false
    @State private var hasBed = Eyes.hasBed

    var body: some View {
        Form {
            Section { Text(step.kind.emoji).font(.system(size: 64)).frame(maxWidth: .infinity); Text(step.kind.blurb).foregroundStyle(Theme.soft) }
            if step.kind == .math {
                Picker("Difficulty", selection: $step.difficulty) { ForEach(Difficulty.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
            }
            if !step.kind.amounts.isEmpty {
                Section(step.kind.amountLabel) {
                    Picker(step.kind.amountLabel, selection: $step.amount) { ForEach(step.kind.amounts, id: \.self) { Text("\($0)").tag($0) } }.pickerStyle(.segmented)
                }
            }
            if step.kind == .phrase {
                Section { TextField("Leave empty for a random one", text: $step.phrase, axis: .vertical) } header: { Text("Your phrase") }
            }
            if step.kind == .barcode {
                Section { Button(step.barcode.isEmpty ? "Scan the item" : "Scan a different item") { scanning = true } } footer: {
                    Text(step.barcode.isEmpty ? "Until you do, any barcode stops the alarm." : "Saved. Keep that item far from your bed.")
                }
            }
            if step.kind == .bed {
                Section { Button(hasBed ? "Take a new photo" : "Photograph your made bed") { bed = true } } footer: {
                    Text(hasBed ? "Each morning is compared with this photo." : "Until you do, any photo of a bed stops the alarm.")
                }
            }
            Section { Button("Try it now, without sound") { trying = true } }
        }
        .navigationTitle(step.kind.title)
        .fullScreenCover(isPresented: $trying) { TryView(step: step) }
        .fullScreenCover(isPresented: $scanning) { BarcodeSetupView { step.barcode = $0 } }
        .fullScreenCover(isPresented: $bed) { BedSetupView { hasBed = true } }
    }
}

struct TryView: View {
    @Environment(\.dismiss) private var dismiss
    let step: ObjectiveStep
    @State private var worked = false
    var body: some View {
        VStack {
            HStack { Text("Practice").font(.headline); Spacer(); Button("Close") { dismiss() } }
            if worked {
                Spacer(); Text("🎉").font(.system(size: 90)); Text("That works!").font(.largeTitle.bold()); Spacer()
                Button("Done") { dismiss() }.buttonStyle(BigButton())
            } else { MissionView(step: step, preview: true) { worked = true } }
        }.padding(18).background(Theme.dawn.ignoresSafeArea())
    }
}

struct ObjectivePicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var group: ObjectiveGroup?
    @State private var trying: ObjectiveStep?
    let pick: (ObjectiveKind) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                Picker("Group", selection: $group) {
                    Text("All").tag(ObjectiveGroup?.none)
                    ForEach(ObjectiveGroup.allCases, id: \.self) { Text($0.rawValue).tag(ObjectiveGroup?.some($0)) }
                }.pickerStyle(.segmented)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    ForEach(ObjectiveKind.allCases.filter { group == nil || $0.group == group }) { k in
                        Card(padding: 14) {
                            VStack(spacing: 8) {
                                Button { pick(k); dismiss() } label: {
                                    VStack(spacing: 6) {
                                        Text(k.emoji).font(.system(size: 48))
                                        Text(k.title).font(.headline).foregroundStyle(Theme.ink)
                                        Text(k.blurb).font(.caption).foregroundStyle(Theme.soft).frame(minHeight: 46, alignment: .top)
                                    }.frame(maxWidth: .infinity)
                                }
                                Button("Try it") { trying = ObjectiveStep(k) }.font(.subheadline.weight(.semibold)).buttonStyle(.bordered)
                            }.multilineTextAlignment(.center)
                        }
                    }
                }
            }
            .padding(.horizontal, 18).background(Color(hex: 0xF7F7F9))
            .navigationTitle("Choose Objective").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .fullScreenCover(item: $trying) { TryView(step: $0) }
        }
    }
}

struct SoundPicker: View {
    @Binding var choice: String
    @ObservedObject private var player = SoundPlayer.shared
    @State private var lastPlayed: String?
    @EnvironmentObject var store: Store
    var body: some View {
        List {
            ForEach(AlarmSound.groups, id: \.self) { g in
                Section(g) {
                    ForEach(AlarmSound.all.filter { $0.group == g }) { s in
                        HStack(spacing: 12) {
                            Button { choice = s.id } label: {
                                HStack(spacing: 12) {
                                    RoundedRectangle(cornerRadius: 6).fill(Color(hex: s.color)).frame(width: 22, height: 28)
                                    Text(s.name).foregroundStyle(Theme.ink)
                                    Spacer()
                                    if choice == s.id { Image(systemName: "checkmark").foregroundStyle(Theme.accent).accessibilityLabel("Chosen") }
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Button { if player.playing == s.file { player.stop() } else { lastPlayed = s.file; player.play(s.file, loop: false) } } label: {
                                Image(systemName: player.playing == s.file ? "stop.circle.fill" : "play.circle.fill").font(.title2).foregroundStyle(Theme.ink).frame(width: 44, height: 44)
                            }.buttonStyle(.plain).accessibilityLabel(player.playing == s.file ? "Stop" : "Play \(s.name)")
                        }
                    }
                }
            }
        }
        .navigationTitle("Sound")
        .onDisappear { if !store.mustShow, let f = lastPlayed { player.stop(f) } }
    }
}
