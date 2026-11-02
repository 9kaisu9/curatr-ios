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
            .background(CuratrColor.surface)
            .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(Capsule())
    }

    private var format: DecimalInputFormat {
        DecimalInputFormat(fractionLength: fractionLength, locale: .current)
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

/// How `BoundedDecimalField`, and a Number Field's bounds in the Schema builder, show and read a
/// number. Shown in the region's own style; read with either a point or a comma as the decimal
/// separator, because the decimal keypad offers the keyboard language's separator, which needn't
/// be the region's — a German region on an English keyboard types "7.1", which the region's own
/// format would read as 7,0.
///
/// Never grouped: whatever is shown is read back when the field loses focus, and a grouping
/// separator would read as a decimal one ("1.234" for 1234 coming back as 1.234).
struct DecimalInputFormat: ParseableFormatStyle {
    var fractionLength: Int?
    var locale: Locale

    func format(_ value: Double) -> String {
        let style = FloatingPointFormatStyle<Double>(locale: locale).grouping(.never)
        guard let fractionLength else { return style.format(value) }
        return style.precision(.fractionLength(fractionLength)).format(value)
    }

    var parseStrategy: Strategy { Strategy() }

    struct Strategy: ParseStrategy {
        struct NotANumber: Error {}

        func parse(_ value: String) throws -> Double {
            let text = value.trimmingCharacters(in: .whitespaces)
            guard text.wholeMatch(of: /-?(\d+([.,]\d*)?|[.,]\d+)/) != nil,
                  let number = Double(text.replacingOccurrences(of: ",", with: "."))
            else { throw NotANumber() }
            return number
        }
    }
}
