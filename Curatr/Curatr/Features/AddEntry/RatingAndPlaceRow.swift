import SwiftUI

/// Rating and Place side by side on the Add Entry and Edit Entry forms, under Name and Main Photo.
/// A Rating is at most "10.0", so it takes a narrow box and the Place has the rest of the row. Each
/// shows only while the List's Schema has it on; with one off, the other has the row to itself.
struct RatingAndPlaceRow: View {
    let schema: SchemaDraft
    @Binding var rating: Double?
    @Binding var place: Place?
    var isRatingVoiceFilled = false
    var isPlaceVoiceFilled = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if schema.ratingEnabled || schema.placesEnabled {
            dynamicTypeSize.sideBySideLayout {
                if schema.ratingEnabled {
                    VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                        FieldLabel(text: "Rating", isRequired: schema.ratingRequired, isVoiceFilled: isRatingVoiceFilled)
                        RatingFieldControl(rating: $rating)
                    }
                    .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : 96, alignment: .leading)
                }
                if schema.placesEnabled {
                    PlaceFormRow(place: $place, isRequired: schema.placesRequired, isVoiceFilled: isPlaceVoiceFilled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
