import SwiftUI

/// Curatr's search field, in the page rather than the system's glass search bar (ADR-0012):
/// `CuratrTextField`'s pill (`curatrFieldPill`) with a magnifier in front and, while there's text, a button that clears
/// it. Return puts the keyboard away; the search itself runs as it's typed, wherever `text` goes.
struct CuratrSearchField: View {
    let prompt: String
    @Binding var text: String

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: CuratrSpacing.small) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(CuratrColor.secondaryText)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .curatrText(.body)
                .tint(CuratrColor.text)
                .focused($isFocused)
                .onSubmit { isFocused = false }
                .autocorrectionDisabled()
                .accessibilityLabel(prompt)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(CuratrColor.secondaryText)
                }
                .buttonStyle(.curatr)
                .accessibilityLabel("Clear search")
            }
        }
        .curatrFieldPill()
    }
}

#Preview {
    @Previewable @State var text = "Pad"
    VStack(spacing: CuratrSpacing.large) {
        CuratrSearchField(prompt: "Search by Name", text: $text)
        CuratrSearchField(prompt: "Search by Name or Place", text: .constant(""))
    }
    .padding(CuratrSpacing.screenHorizontal)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(CuratrColor.background)
}
