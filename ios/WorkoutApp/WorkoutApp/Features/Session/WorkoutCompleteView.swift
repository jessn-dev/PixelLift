import SwiftUI

/// What a finished workout adds up to (redesign 2026-12-01).
struct WorkoutSummary: Equatable, Identifiable {
    var id = UUID()
    var sets: Int
    /// Weight × reps over working sets, in `unit` (kg sets converted exactly).
    var volume: Decimal
    var unit: WeightUnit
    var minutes: Int
    /// "Bench press · Weight record · 145 lb × 5", for records set today.
    var records: [String]

    /// Built from the session's sets and the diary's records. Warm-ups,
    /// voided and skipped sets don't count.
    static func compute(sessionId: UUID, sets: [SetView], startedAt: Date?, finishedAt: Date,
                        unit: WeightUnit, store: EventStore) -> WorkoutSummary {
        let working = sets.filter { !$0.voided && $0.kind != .warmup && $0.status == SetStatus.done.rawValue }
        let volumeKg = working.reduce(Decimal(0)) { sum, s in
            guard let load = s.load, let w = Weight(text: load, unit: s.weightUnit), let reps = s.reps else { return sum }
            return sum + w.kilograms * Decimal(reps)
        }
        let volume = unit == .kg ? volumeKg : volumeKg / Weight.kgPerLb
        let minutes = startedAt.map { max(0, Int(finishedAt.timeIntervalSince($0) / 60)) } ?? 0
        var records: [String] = []
        for name in Array(Set(working.map(\.exerciseName))).sorted() {
            let all = (try? store.sets(exercise: name)) ?? []
            for r in PersonalRecords.summary(exercise: name, sets: all).records where r.entry.sessionId == sessionId {
                let kind = r.kind == .weight ? "Weight record" : "Rep record"
                records.append("\(name) · \(kind) · \(r.entry.weight.display(in: unit)) × \(r.entry.reps)")
            }
        }
        return WorkoutSummary(sets: working.count, volume: volume, unit: unit, minutes: minutes, records: records)
    }

    /// "12.5k" above 10,000, otherwise the whole number.
    var volumeText: String {
        let value = NSDecimalNumber(decimal: volume).doubleValue
        return value >= 10_000 ? String(format: "%.1fk", value / 1000) : String(Int(value.rounded()))
    }
}

/// The Workout Complete screen: sets, volume and time, records set today,
/// and Done. The trophy is drawn in pixels, PixelLift's small achievement
/// detail (the interface itself stays smooth).
struct WorkoutCompleteView: View {
    let summary: WorkoutSummary
    var done: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 12)
            PixelTrophy().frame(width: 96, height: 96)
            Text("Workout complete!").font(.largeTitle.bold()).foregroundStyle(Theme.textPrimary)
            HStack(spacing: 0) {
                stat("\(summary.sets)", "Sets")
                stat(summary.volumeText, summary.unit == .kg ? "Kg" : "Lbs")
                stat("\(summary.minutes)", "Min")
            }
            .glassCard()
            if !summary.records.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("New records", systemImage: "trophy.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.orange)
                    ForEach(summary.records, id: \.self) { Text($0).font(.subheadline) }
                }
                .glassCard()
                .accessibilityIdentifier("completeRecords")
            }
            Spacer()
            Button("Done", action: done)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("completeDoneButton")
        }
        .padding(Theme.gutter)
        .background(Theme.screenBackground)
        .interactiveDismissDisabled()
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.title.bold().monospacedDigit()).foregroundStyle(Theme.textPrimary)
            Text(label).font(.subheadline).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// A small pixel-art trophy (12 × 12 cells).
struct PixelTrophy: View {
    private static let rows = [
        "############",
        "#.########.#",
        "#.########.#",
        ".##########.",
        "..########..",
        "...######...",
        "....####....",
        ".....##.....",
        ".....##.....",
        "....####....",
        "...######...",
        "...######...",
    ]

    var body: some View {
        Canvas { context, size in
            let cell = min(size.width, size.height) / 12
            for (y, row) in Self.rows.enumerated() {
                for (x, c) in row.enumerated() where c == "#" {
                    let rect = CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell)
                    context.fill(Path(rect), with: .color(y < 7 ? Theme.orange : Theme.accent))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
