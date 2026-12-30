import Charts
import SwiftUI

struct AnalyticsView: View {
    @EnvironmentObject var store: Store
    @State private var range = 7

    var body: some View {
        let c = Stats.compare(store.data.records, days: range == 0 ? nil : range, now: store.now)
        let avg = c.now.average ?? 0
        let span = range == 0 ? "period" : "\(range) days"
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Analytics").font(.largeTitle.bold())
                Text("\(c.now.count) wake-up\(c.now.count == 1 ? "" : "s")").foregroundStyle(Theme.soft)
                Picker("Range", selection: $range) { Text("7D").tag(7); Text("30D").tag(30); Text("90D").tag(90); Text("All").tag(0) }.pickerStyle(.segmented)
                if c.now.count == 0 {
                    Card { Text("Win a morning and your numbers show up here.").foregroundStyle(Theme.soft) }
                } else {
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            head("Average wake-up", Stats.clock(avg))
                            if let b = c.before.average {
                                let d = Stats.offset(avg, from: b)
                                change(d <= 0, "\(Stats.length(minutes: d)) \(d <= 0 ? "earlier" : "later")", span)
                            }
                            Chart(c.wins) { r in
                                LineMark(x: .value("Day", r.firedAt), y: .value("Time", wake(r)))
                                    .interpolationMethod(.monotone).foregroundStyle(Theme.accent)
                                PointMark(x: .value("Day", r.firedAt), y: .value("Time", wake(r))).foregroundStyle(Theme.accent)
                            }
                            .chartYScale(domain: .automatic(includesZero: false))
                            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { v in AxisGridLine(); AxisValueLabel { if let m = v.as(Double.self) { Text(Stats.clock(m)) } } } }
                            .frame(height: 130)
                            Divider()
                            HStack {
                                small("Wake-ups", "\(c.now.count)"); Spacer()
                                small("Earliest", Stats.clock(c.now.earliest ?? 0)); Spacer()
                                small("Latest", Stats.clock(c.now.latest ?? 0))
                            }
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            head("Wake-up consistency", "±\(Stats.length(minutes: c.now.spread ?? 0))")
                            if let b = c.before.spread, let n = c.now.spread {
                                change(n <= b, "\(Stats.length(minutes: n - b)) \(n <= b ? "steadier" : "less steady")", span)
                            }
                            Chart(c.wins) { r in
                                BarMark(x: .value("Day", r.firedAt, unit: .day), y: .value("Minutes from average", Stats.offset(wake(r), from: avg)))
                                    .foregroundStyle(Theme.ink.opacity(0.8))
                            }
                            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in AxisGridLine(); AxisValueLabel { if let m = v.as(Double.self) { Text(m == 0 ? "avg" : "\(m > 0 ? "+" : "−")\(Stats.length(minutes: m))") } } } }
                            .frame(height: 150)
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            head("Time to finish", Stats.length(seconds: c.now.response ?? 0))
                            if let b = c.before.response, let n = c.now.response {
                                change(n <= b, "\(Stats.length(seconds: abs(n - b))) \(n <= b ? "faster" : "slower")", span)
                            }
                            Text("From the first ring to the last objective.").font(.subheadline).foregroundStyle(Theme.soft)
                        }
                    }
                }
            }.padding(18)
        }.background(Theme.dawn.ignoresSafeArea())
    }

    private func wake(_ r: WakeRecord) -> Double { Stats.minutes(r.doneAt ?? r.firedAt) }
    private func head(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(t).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft); Text(v).font(.system(size: 38, weight: .bold, design: .rounded)) }
    }
    private func small(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 3) { Text(t).font(.caption).foregroundStyle(Theme.soft); Text(v).font(.headline) }
    }
    private func change(_ good: Bool, _ text: String, _ span: String) -> some View {
        HStack(spacing: 4) { Text(text).fontWeight(.semibold).foregroundStyle(good ? Theme.good : Theme.ink); Text("vs previous \(span)").foregroundStyle(Theme.soft) }.font(.subheadline)
    }
}
