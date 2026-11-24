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
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(CuratrColor.text)
                    }
                }
                .frame(width: 22, height: 22)
                .curatrShape(.checkbox, fill: isOn ? CuratrColor.selected : CuratrColor.atRest, elevation: .pressable)
                Text(title)
                    .curatrText(.body)
            }
        }
        .buttonStyle(.curatr)
    }
}
