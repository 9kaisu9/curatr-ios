import SwiftUI

/// The compact icon selector shown inline next to the Name field, mirroring the RN reference's
/// `IconPicker` in `compact` mode: a label above a fixed 70×50 box showing either the chosen
/// icon or a "+" placeholder, tapping it opens `IconPickerModalView`.
struct IconPickerCompactView: View {
    @Binding var icon: String?

    @State private var isPickerPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Icon")
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.black)
            Button {
                isPickerPresented = true
            } label: {
                Group {
                    if let icon {
                        Image(systemName: icon)
                            .foregroundStyle(CuratrColor.black)
                    } else {
                        Image(systemName: "plus")
                            .foregroundStyle(CuratrColor.gray)
                    }
                }
                .font(.system(size: 22))
                .frame(width: 70, height: 50)
                .background(CuratrColor.white)
                .overlay(
                    RoundedRectangle(cornerRadius: CuratrRadius.large)
                        .stroke(CuratrColor.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
            }
            .buttonStyle(.curatr)
        }
        .sheet(isPresented: $isPickerPresented) {
            IconPickerModalView(selectedIcon: $icon)
        }
    }
}
