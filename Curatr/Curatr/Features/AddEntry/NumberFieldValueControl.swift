import SwiftUI

/// A bounded numeric input for a Number Field's value: clamps to `lowerBound`/`upperBound` when
/// the Schema set them, and stays unrestricted when it didn't — a Field nobody bounded never
/// invents a limit.
struct NumberFieldValueControl: View {
    @Binding var value: FieldValue?
    let lowerBound: Double?
    let upperBound: Double?

    var body: some View {
        BoundedDecimalField(value: numberBinding, lowerBound: lowerBound, upperBound: upperBound, fractionLength: nil)
    }

    private var numberBinding: Binding<Double?> {
        Binding(
            get: { value?.number },
            set: { newValue in value = newValue.map(FieldValue.number) }
        )
    }
}
