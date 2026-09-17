import SwiftUI

/// The inert placeholder Main Photo and any Photo Field render as: a square photo tile — the same
/// shape `IconPickerCompactView` uses for a List's own image — rather than a pill, so it reads as
/// a photo control and not a text field. Honestly labelled as not yet available (story 16) rather
/// than silently omitted, since real capture is Photo's own unbuilt surface.
struct PhotoPlaceholderView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
            ZStack {
                RoundedRectangle(cornerRadius: CuratrRadius.large)
                    .fill(CuratrColor.white)
                Image(systemName: "photo")
                    .font(.system(size: 22))
                    .foregroundStyle(CuratrColor.gray)
            }
            .frame(width: 70, height: 50)
            .overlay(
                RoundedRectangle(cornerRadius: CuratrRadius.large)
                    .stroke(CuratrColor.border, lineWidth: 1)
            )
            Text("Not available yet")
                .font(.muli(11))
                .foregroundStyle(CuratrColor.gray)
        }
        .opacity(0.6)
        .disabled(true)
    }
}
