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
            .curatrText(.body)
            .padding(.horizontal, CuratrSpacing.medium)
            .frame(minHeight: 50)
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
                value = BoundedDecimal.committing(
                    newValue, over: value, lowerBound: lowerBound, upperBound: upperBound, fractionLength: fractionLength
                )
            }
        )
    }
}

/// What `BoundedDecimalField` stores when a value is committed — pulled out of the view so the rule
/// is testable on its own.
enum BoundedDecimal {
    /// `newValue` clamped to the bounds and rounded to `fractionLength`, unless it is the value
    /// already held: bounds constrain what is being entered, never what is already stored
    /// (ADR-0002), so an Entry saved before its Number Field's bounds narrowed keeps its
    /// out-of-range value through an edit that never changed it — even when the text field
    /// recommits it on losing focus.
    static func committing(
        _ newValue: Double?,
        over current: Double?,
        lowerBound: Double?,
        upperBound: Double?,
        fractionLength: Int?
    ) -> Double? {
        guard var newValue else { return nil }
        guard newValue != current else { return current }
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
        return newValue
    }
}
