import Charts
import SwiftUI

/// One exercise's records (Personal Records v0,
/// `docs/designs/personal_records_v0.md`): the heaviest set, and every weight
/// and rep record, newest first. Computed from the diary each time it opens.
struct ExerciseRecordsView: View {
    let exercise: String
    @Environment(EventStore.self) private var store
    @AppStorage(UnitSetting.key) private var unitRaw = UnitSetting.regionDefault.rawValue
    @State private var summary = PersonalRecords.Summary(bestWeight: nil, bestWeightIsReference: false, records: [])
    /// Estimated 1RM per session (2026-12-01), kept apart from the records.
    @State private var strength: [Strength.Point] = []

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .kg }

    var body: some View {
        List {
            Group {
                Section {
                    if let best = Strength.best(strength), let latest = strength.last {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(Strength.display(latest.kilograms, in: unit)).font(.title.bold().monospacedDigit())
                                if let change = Strength.change(strength, since: Date().addingTimeInterval(-90 * 86_400)) {
                                    Text(String(format: "%+.0f%% in 3 months", change * 100))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(change >= 0 ? Theme.green : Theme.orange)
                                }
                            }
                            .accessibilityIdentifier("e1rmLatest")
                            if strength.count >= 2 {
                                Chart(strength, id: \.sessionId) { p in
                                    LineMark(x: .value("Date", p.date),
                                             y: .value("Estimated 1RM", NSDecimalNumber(decimal: unit == .kg ? p.kilograms : p.kilograms / Weight.kgPerLb).doubleValue))
                                        .foregroundStyle(Theme.accent)
                                    PointMark(x: .value("Date", p.date),
                                              y: .value("Estimated 1RM", NSDecimalNumber(decimal: unit == .kg ? p.kilograms : p.kilograms / Weight.kgPerLb).doubleValue))
                                        .foregroundStyle(Theme.accent)
                                }
                                .chartYScale(domain: .automatic(includesZero: false))
                                .frame(height: 160)
                                .accessibilityLabel("Estimated 1RM over time")
                            }
                            Text("Estimated 1RM record: \(Strength.display(best.kilograms, in: unit)), from \(best.weight.display(in: unit)) × \(best.reps) on \(best.date.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    } else {
                        Text("Log a working set of 1 to 12 reps with a weight to see your estimated 1RM.")
                            .foregroundStyle(Theme.textSecondary)
                    }
                } header: {
                    Text("Estimated 1RM")
                } footer: {
                    Text("Epley formula: weight × (1 + reps ÷ 30), from your best working set each session. Warm-ups and sets over 12 reps don't count.")
                }
                Section("Best weight") {
                    if let best = summary.bestWeight {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line(best)).font(.headline).accessibilityIdentifier("bestWeight")
                            // JBN's wording (2026-11-29): factual, not a record.
                            Text(summary.bestWeightIsReference
                                 ? "First recorded session · \(best.date.formatted(date: .abbreviated, time: .omitted))"
                                 : best.date.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    } else {
                        Text("No completed sets with a weight yet.").foregroundStyle(Theme.textSecondary)
                    }
                }
                Section("Records") {
                    if summary.records.isEmpty {
                        Text("No records yet. Records start after your first session.")
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        ForEach(Array(summary.records.enumerated()), id: \.offset) { _, r in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(r.kind == .weight ? "Weight record" : "Rep record") · \(line(r.entry))")
                                Text("\(r.entry.date.formatted(date: .abbreviated, time: .omitted)) · was \(line(r.previous))")
                                    .font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.screenBackground)
        .navigationTitle(exercise)
        .task(id: store.revision) {
            let sets = (try? store.sets(exercise: exercise)) ?? []
            summary = PersonalRecords.summary(exercise: exercise, sets: sets)
            strength = Strength.history(exercise: exercise, sets: sets)
        }
    }

    private func line(_ e: PersonalRecords.Entry) -> String {
        "\(e.weight.display(in: unit)) × \(e.reps)"
    }
}
