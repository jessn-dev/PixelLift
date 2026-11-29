import SwiftUI

/// One exercise's records (Personal Records v0,
/// `docs/designs/personal_records_v0.md`): the heaviest set, and every weight
/// and rep record, newest first. Computed from the diary each time it opens.
struct ExerciseRecordsView: View {
    let exercise: String
    @Environment(EventStore.self) private var store
    @AppStorage(UnitSetting.key) private var unitRaw = UnitSetting.regionDefault.rawValue
    @State private var summary = PersonalRecords.Summary(bestWeight: nil, bestWeightIsReference: false, records: [])

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .kg }

    var body: some View {
        List {
            Section("Best weight") {
                if let best = summary.bestWeight {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line(best)).font(.headline).accessibilityIdentifier("bestWeight")
                        // Author's wording (2026-11-29): factual, not a record.
                        Text(summary.bestWeightIsReference
                             ? "First recorded session · \(best.date.formatted(date: .abbreviated, time: .omitted))"
                             : best.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text("No completed sets with a weight yet.").foregroundStyle(.secondary)
                }
            }
            Section("Records") {
                if summary.records.isEmpty {
                    Text("No records yet. Records start after your first session.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(summary.records.enumerated()), id: \.offset) { _, r in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(r.kind == .weight ? "Weight record" : "Rep record") · \(line(r.entry))")
                            Text("\(r.entry.date.formatted(date: .abbreviated, time: .omitted)) · was \(line(r.previous))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.screenBackground)
        .navigationTitle(exercise)
        .task(id: store.revision) {
            summary = PersonalRecords.summary(exercise: exercise, sets: (try? store.sets(exercise: exercise)) ?? [])
        }
    }

    private func line(_ e: PersonalRecords.Entry) -> String {
        "\(e.weight.display(in: unit)) × \(e.reps)"
    }
}
