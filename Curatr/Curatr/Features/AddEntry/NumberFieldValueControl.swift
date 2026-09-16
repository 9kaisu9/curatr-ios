import SwiftUI

/// A bounded numeric input for a Number Field's value: clamps to `lowerBound`/`upperBound` when
/// the Schema set them, and stays unrestricted when it didn't — a Field nobody bounded never
/// invents a limit.
struct NumberFieldValueControl: View {
    @Binding var value: FieldValue?
    let lowerBound: Double?
    let upperBound: Double?

    var body: some View {
        TextField("Number", value: numberBinding, format: .number)
            .keyboardType(.decimalPad)
            .font(.muli(14))
            .padding(.horizontal, CuratrSpacing.medium)
            .frame(height: 50)
            .background(CuratrColor.white)
            .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(Capsule())
    }

    private var numberBinding: Binding<Double?> {
        Binding(
            get: {
                if case let .number(number) = value { return number }
                return nil
            },
            set: { newValue in
                guard let newValue else {
                    value = nil
                    return
                }
                value = .number(clamped(newValue))
            }
        )
    }

    private func clamped(_ number: Double) -> Double {
        var result = number
        if let lowerBound {
            result = max(result, lowerBound)
        }
        if let upperBound {
            result = min(result, upperBound)
        }
        return result
    }
}
