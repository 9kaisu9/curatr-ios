import SwiftUI

/// The Entry's own Rating control: 0.0–10.0 to one decimal, as the app's horizontally-scrolling
/// pill row (the same idiom as a Field-Type row or an Options row) rather than a native slider or
/// stepper.
struct RatingFieldControl: View {
    @Binding var rating: Double?

    private static let steps: [Double] = (0...100).map { Double($0) / 10 }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CuratrSpacing.small) {
                ForEach(Self.steps, id: \.self) { step in
                    pill(for: step)
                }
            }
        }
    }

    private func pill(for step: Double) -> some View {
        let isSelected = rating == step
        return Button {
            rating = step
        } label: {
            Text(formatted(step))
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.black)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .background(isSelected ? CuratrColor.rating : CuratrColor.white)
                .curatrPillShape()
        }
        .buttonStyle(.curatr)
    }

    private func formatted(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}
