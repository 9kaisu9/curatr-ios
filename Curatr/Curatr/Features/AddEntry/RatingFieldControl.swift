import SwiftUI

/// The Entry's own Rating control: a bounded decimal entry field, 0.0–10.0, rounded to one
/// decimal place — typed, not tapped from a row of options.
struct RatingFieldControl: View {
    @Binding var rating: Double?

    var body: some View {
        BoundedDecimalField(value: $rating, lowerBound: 0, upperBound: 10, fractionLength: 1)
    }
}
