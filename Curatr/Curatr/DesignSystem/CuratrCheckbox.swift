import SwiftUI

/// Curatr's checkbox: a custom square-and-checkmark icon, never the native `Toggle` switch.
struct CuratrCheckbox: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: CuratrSpacing.small) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(CuratrColor.border, lineWidth: 1)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(isOn ? CuratrColor.primaryActive : CuratrColor.white)
                        )
                        .frame(width: 22, height: 22)
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(CuratrColor.black)
                    }
                }
                Text(title)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.black)
            }
        }
        .buttonStyle(.curatr)
    }
}
