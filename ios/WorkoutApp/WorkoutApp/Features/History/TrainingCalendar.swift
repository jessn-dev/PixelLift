import SwiftUI

/// The month grid at the top of History (author's decision, 2026-12-01):
/// "Have I been consistent?" Days with a completed workout get a dot, from
/// the actual workout records. No rest days or future workouts are implied:
/// programs have no dates.
struct TrainingCalendar: View {
    /// The days (start of day) that have at least one session with entries.
    let trainedDays: Set<Date>
    @Binding var selected: Date?
    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()

    private var calendar: Calendar { Calendar.current }

    /// The month's days, with leading blanks so the 1st sits under its weekday.
    private var cells: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let firstWeekday = calendar.component(.weekday, from: month)
        let blanks = (firstWeekday - calendar.firstWeekday + 7) % 7
        let days = range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
        return Array(repeating: nil, count: blanks) + days
    }

    private var trainedThisMonth: Int {
        trainedDays.filter { calendar.isDate($0, equalTo: month, toGranularity: .month) }.count
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Previous month")
                Spacer()
                Text(month, format: .dateTime.month(.wide).year()).font(.headline)
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Next month")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.textPrimary)
            let symbols = calendar.veryShortStandaloneWeekdaySymbols
            let ordered = Array(symbols[(calendar.firstWeekday - 1)...] + symbols[..<(calendar.firstWeekday - 1)])
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(Array(ordered.enumerated()), id: \.offset) { _, s in
                    Text(s).font(.caption2).foregroundStyle(Theme.textSecondary)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day { dayCell(day) } else { Color.clear.frame(height: 36) }
                }
            }
            Text(trainedThisMonth == 1 ? "1 training day this month" : "\(trainedThisMonth) training days this month")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityIdentifier("trainingDaysThisMonth")
        }
        .accessibilityIdentifier("trainingCalendar")
    }

    private func dayCell(_ day: Date) -> some View {
        let trained = trainedDays.contains(calendar.startOfDay(for: day))
        let isSelected = selected.map { calendar.isDate($0, inSameDayAs: day) } ?? false
        let isToday = calendar.isDateInToday(day)
        return Button {
            selected = isSelected ? nil : calendar.startOfDay(for: day)
        } label: {
            VStack(spacing: 2) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.subheadline.weight(isToday ? .bold : .regular).monospacedDigit())
                    .foregroundStyle(isSelected ? Theme.onFill : Theme.textPrimary)
                Circle().fill(trained ? (isSelected ? Theme.onFill : Theme.accent) : .clear).frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(isSelected ? Theme.accent : (isToday ? Theme.raised : .clear),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!trained)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (trained ? ", trained" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func shift(_ months: Int) {
        if let m = calendar.date(byAdding: .month, value: months, to: month) { month = m }
        selected = nil
    }
}
