import SwiftUI

/// The inert placeholder Main Photo and any Photo Field render as: honestly labelled as not yet
/// available rather than silently omitted (story 16), since real capture is Photo's own unbuilt
/// surface.
struct PhotoPlaceholderView: View {
    var label: String = "Photo"

    var body: some View {
        HStack(spacing: CuratrSpacing.small) {
            Image(systemName: "photo")
                .foregroundStyle(CuratrColor.gray)
            Text("\(label) isn't available yet")
                .font(.muli(13))
                .foregroundStyle(CuratrColor.gray)
            Spacer()
        }
        .padding(.horizontal, CuratrSpacing.medium)
        .frame(height: 50)
        .background(CuratrColor.white)
        .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(Capsule())
        .opacity(0.6)
        .disabled(true)
    }
}
