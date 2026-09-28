import SwiftUI

/// A pill-styled decimal input, optionally clamped to `lowerBound`/`upperBound` and rounded to
/// `fractionLength` decimal places — shared by a Number Field's value (unrestricted precision,
/// bounds only if the Schema set them) and the Rating control (fixed 0–10 range, one decimal).
struct BoundedDecimalField: View {
    @Binding var value: Double?
    var lowerBound: Double?
    var upperBound: Double?
    /// Decimal places to round to on entry, or `nil` for unrestricted precision.
    var fractionLength: Int?

    var body: some View {
        TextField("Number", value: boundedBinding, format: format)
            .keyboardType(.decimalPad)
            .font(.muli(14))
            .padding(.horizontal, CuratrSpacing.medium)
            .frame(height: 50)
            .background(CuratrColor.white)
            .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(Capsule())
    }

    private var format: FloatingPointFormatStyle<Double> {
        guard let fractionLength else { return .number }
        return .number.precision(.fractionLength(fractionLength))
    }

    private var boundedBinding: Binding<Double?> {
        Binding(
            get: { value },
            set: { newValue in
                guard var newValue else {
                    value = nil
                    return
                }
                if let lowerBound {
                    newValue = max(newValue, lowerBound)
                }
                if let upperBound {
                    newValue = min(newValue, upperBound)
                }
                if let fractionLength {
                    let scale = pow(10, Double(fractionLength))
                    newValue = (newValue * scale).rounded() / scale
                }
                value = newValue
            }
        )
    }
}
