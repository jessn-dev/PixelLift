import SwiftUI

/// Plate entry for a barbell set (JBN's design, 2026-11-30): pick the bar,
/// count plates on one side (both sides follow), or load the sides
/// independently. The total goes into the weight field, which stays
/// editable: plate entry is never required.
struct PlatePanel: View {
    @Binding var load: PlateLoad
    /// Called with a new bar weight, to remember it for this exercise.
    var onBarChange: (Decimal) -> Void

    @State private var askCopySide = false
    @State private var customBar = ""
    @State private var askCustomBar = false

    private var unit: WeightUnit { load.unit }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Menu {
                    ForEach(Plates.barPresets(unit), id: \.weight) { preset in
                        Button("\(preset.name) · \(Weight(value: preset.weight, unit: unit).display)") { setBar(preset.weight) }
                    }
                    Button("Custom…") {
                        customBar = load.bar
                        askCustomBar = true
                    }
                } label: {
                    Label("Bar \(load.bar) \(unit.rawValue)", systemImage: "line.horizontal.3")
                        .font(.subheadline.weight(.semibold))
                }
                .accessibilityIdentifier("barMenu")
                Spacer()
                Toggle("Load sides independently", isOn: Binding(
                    get: { load.isIndependent },
                    set: { on in if on { load.setIndependent(true) } else { askCopySide = true } }))
                    .toggleStyle(.switch)
                    .font(.caption)
                    .fixedSize()
                    .accessibilityIdentifier("independentToggle")
            }
            if load.isIndependent {
                HStack {
                    Spacer().frame(width: 64)
                    Text("Left").frame(maxWidth: .infinity)
                    Text("Right").frame(maxWidth: .infinity)
                }
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            } else {
                Text("Plates on each side").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            ForEach(Plates.denominations(unit), id: \.self) { plate in
                HStack(spacing: 8) {
                    Text(Weight(value: plate, unit: unit).display)
                        .font(.subheadline.monospacedDigit())
                        .frame(width: 64, alignment: .leading)
                    stepper(plate, right: false)
                    if load.isIndependent { stepper(plate, right: true) }
                }
            }
            HStack {
                Text("Total \(Weight(value: load.total, unit: unit).display)")
                    .font(.headline)
                    .accessibilityIdentifier("plateTotal")
                Spacer()
            }
            if load.isUneven {
                Label("Uneven: left \(Weight(value: load.leftTotal, unit: unit).display), right \(Weight(value: load.rightTotal, unit: unit).display)",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(Theme.orange)
                    .accessibilityIdentifier("unevenWarning")
            }
        }
        .padding(12)
        .background(Theme.raised.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .confirmationDialog("Use one side for both?", isPresented: $askCopySide, titleVisibility: .visible) {
            Button("Copy left to both sides") { load.setIndependent(false, keepRight: false) }
            Button("Copy right to both sides") { load.setIndependent(false, keepRight: true) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Bar weight", isPresented: $askCustomBar) {
            TextField(unit.rawValue, text: $customBar).keyboardType(.decimalPad)
            Button("Use") { if let w = Weight(text: customBar, unit: unit) { setBar(w.value) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func setBar(_ weight: Decimal) {
        load.bar = Weight(value: weight, unit: unit).storageString
        onBarChange(weight)
    }

    private func stepper(_ plate: Decimal, right: Bool) -> some View {
        let n = load.count(of: plate, right: right)
        let label = "\(Weight(value: plate, unit: unit).display) \(right ? "right" : (load.isIndependent ? "left" : "each side"))"
        // `.contentShape(.rect)`: with the plain style only drawn pixels take
        // taps, and the minus glyph is under 2 pt tall, so "−" seemed dead on
        // the phone (TestFlight feedback, build 12, 2026-12-02).
        return HStack(spacing: 0) {
            Button { load.set(plate, count: max(0, n - 1), right: right) } label: {
                Image(systemName: "minus").frame(width: 36, height: 32).contentShape(.rect)
            }
            .disabled(n == 0)
            .accessibilityIdentifier("plateMinus")
            Text("\(n)").font(.body.monospacedDigit().weight(.semibold)).frame(minWidth: 28)
            Button { load.set(plate, count: n + 1, right: right) } label: {
                Image(systemName: "plus").frame(width: 36, height: 32).contentShape(.rect)
            }
            .accessibilityIdentifier("platePlus")
        }
        .buttonStyle(.plain)
        .background(Theme.raised, in: Capsule())
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(n)")
        .accessibilityAdjustableAction { dir in
            load.set(plate, count: dir == .increment ? n + 1 : max(0, n - 1), right: right)
        }
    }
}
